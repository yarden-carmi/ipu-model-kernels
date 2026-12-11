{# Linear and residual addition, then row-wise layer normalization. #}
{% macro dot(src, bias=false, aligned=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if bias and loop.first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if bias and loop.last %} ; SET LR2 LR8 ; SET LR3 LR11{% elif not bias and loop.first %} ; INC LR3 1{% elif not bias and loop.last %}{% if aligned %} ; BNE LR3 LR1 lane{% else %} ; DEC LR7 1 ; BEQ LR3 LR1 advance{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set q = cr.qf_in1 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% macro split(ds, count) %}
{% for p in range(count) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} CR15 LR1 ;;
{% if not loop.last %}
    LD.MULT R0 LR1 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR1 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro average() %}
    ADD LR1 LR13 CR0 ;;
    {{ split(one, 3) }}
    SET LR4 LR9 ; LD.MULT.CYCLIC LR4 CR0 LR0 ;;
{% for p in range(3) %}
    SET LR1 LR13 ; LD.MULT R0 LR1 CR15 ;;
{% for j in range(3) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if p == 0 and j == 0 %}.FIRST{% endif %}{% if j < 2 %} ; INC LR1 1 ; LD.MULT R0 LR1 CR15{% elif p < 2 %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 CR0 LR0{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% set aligned = s0_k % in0_d3 == 0 %}
    SET LR1 CR0 ;;
{% for i in range(5) %}
    {% if not loop.first %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} CR14 LR1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR11 CR0 ;;
    SET LR13 {{ cr.tiles }} ;;
    ADD LR13 LR13 {{ cr.tiles }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    {{ dot('CR1', true) }}
    SET LR7 {{ cr.s0_k }} ; SET LR1 CR0 ;;
    INC LR1 {{ in0_d3 - 1 }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
lane:
    {{ dot('LR3', aligned=aligned) }}
{% if aligned %}
    INC LR2 1 ; SET LR3 CR0 ; DEC LR7 {{ in0_d3 }} ;;
    BNE LR7 CR0 chunk ;;
{% else %}
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B finish ;;
advance:
    INC LR2 1 ; SET LR3 CR0 ;;
    BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    SET LR1 {{ cr.tiles }} ;;
    SUB LR1 LR1 LR6 ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
{% macro save_added(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} CR15 LR1 ;;
    LD.MULT R0 LR1 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ADD LR7 LR1 {{ cr.tiles }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} CR15 LR7 ;;
{% endmacro %}
    {{ save_added(f) }}
    B tile ;;
last_tile:
    {{ save_added(cr.tail ~ '.L') }}
    SET LR8 LR2 ; SET LR11 LR3 ; DEC LR10 1 ;;
    SET LR1 CR0 ; LD.MULT R0 LR1 CR15 ;;
{% for i in range((s2_channels + 127) // 128) %}
    {% set ds = (cr.tail if loop.last else cr.full) ~ '.L' %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; ADD LR4 LR1 {{ cr.tiles }} ; LD.MULT R0 LR4 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ ds }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 CR15{% endif %} ;;
{% endfor %}
    {{ average() }}
    SET LR1 LR13 ;;
    {{ split(f, 3) }}
    SET LR7 CR0 ; SET LR6 CR0 ;;
    INC LR7 128 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR1 CR15 LR0 ;;
    ADD LR6 LR7 LR7 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 CR15 LR7 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 CR15 LR6 ;;
    SET LR2 CR0 ;;
{% for i in range((s2_channels + 127) // 128) %}
    LD.MULT R0 LR2 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ADD LR4 LR2 {{ cr.tiles }} ; LD.MULT R0 LR4 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
{% for slot in ['LR0','LR7','LR6'] %}
    MULT.RC.VE {{ slot }} CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB{% if loop.last %} ; SET LR1 LR2{% endif %} ;;
{% endfor %}
    {% set ds = (cr.tail if loop.last else cr.full) ~ '.L' %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} CR15 LR1 ;;
    LD.MULT R0 LR1 CR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ADD LR1 LR1 {{ cr.tiles }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} CR15 LR1 ; INC LR2 1 ;;
{% endfor %}
    SET LR1 CR0 ;;
{% for i in range((s2_channels + 127) // 128) %}
    {% set ds = (cr.tail if loop.last else cr.full) ~ '.L' %}
    LD.MULT.CYCLIC LR1 CR15 LR0 ; ADD LR4 LR1 {{ cr.tiles }} ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; LD.MULT R0 LR4 CR15 ;;
{% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ ds }}{% if loop.last %} ; LD.MULT.CYCLIC LR4 CR15 LR0{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR1 1 ;;
{% endfor %}
    {{ average() }}
    LD.MULT R0 LR12 CR0 ; SET LR1 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ADD LR2 LR13 CR0 ;;
    INC LR2 2 ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} CR15 LR2 ;;
    {{ split(f, 2) }}
    LD.MULT.CYCLIC LR2 CR15 LR0 ;;
    LD.MULT R0 LR2 CR15 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; SET LR1 LR13 ;;
    INC LR1 3 ;;
    {{ split(f, 2) }}
    LD.MULT.CYCLIC LR1 CR15 LR6 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 CR15 LR7 ;;
    SET LR1 LR13 ; LD.MULT R0 LR1 CR15 ;;
{% for p in range(2) %}
    MULT.RC.VV LR7 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %} ; INC LR1 1 ; LD.MULT R0 LR1 CR15{% endif %} ;;
{% endfor %}
    {# Split v*y^2, multiply by y, then apply the Newton correction. #}
    INC LR1 2 ;;
    {{ split(f, 2) }}
    DEC LR1 1 ; LD.MULT R0 LR1 CR15 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 CR15 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; SET LR1 LR13 ;;
    INC LR1 3 ;;
    {{ split(f, 2) }}
    DEC LR1 1 ; LD.MULT R0 LR1 CR15 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 CR15 ;;
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; SET LR1 LR13 ;;
    {{ split(f, 2) }}
    LD.MULT.CYCLIC LR1 CR15 LR7 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 CR15 LR0 ; SUB LR5 LR5 {{ cr.tiles }} ;;
    SET LR1 CR0 ; INC LR5 1 ; SET LR7 CR0 ;;
    INC LR7 128 ; SET LR6 CR0 ;;
    ADD LR6 LR7 LR7 ;;
{% for i in range((s2_channels + 127) // 128) %}
    LD.MULT R0 LR1 CR15 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ADD LR2 LR1 {{ cr.tiles }} ; LD.MULT R0 LR2 CR15 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; SET LR3 LR1 ; SET LR1 LR13 ;;
    INC LR1 3 ;;
    {{ split(f, 2) }}
    ADD LR2 LR6 LR7 ; LD.MULT.CYCLIC LR1 CR15 LR6 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 CR15 LR2 ;;
    ADD LR4 LR14 LR3 ; LD.MULT R0 LR4 CR0 ; SET LR1 LR3 ;;
{% for p in range(3) %}
    MULT.RC.VV LR2 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; {% if not loop.last %}ADD LR4 LR4 {{ cr.tiles }}{% else %}ADD LR4 LR15 LR1{% endif %} ; LD.MULT R0 LR4 CR0 ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.tiles }} ; LD.MULT R0 LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.tiles }} ; LD.MULT R0 LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    {% if not loop.last %}INC LR1 1 ; INC LR5 1 ;;{% endif %}
{% endfor %}
    BNE LR10 CR0 row ;;
    HALT ;;
