{% if m == 1 and not bias and k % 128 == 0 and k > 128 %}
    SET LR0 CR0 ; SET LR1 {{ cr.minusone }} ; SET LR2 {{ cr.minusone }} ;;
    SET LR7 {{ cr.chunks }} ;;
gather_chunk:
    SET LR3 {{ cr.minusone }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
gather_lane:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.L ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BLT.S LR3 {{ cr.last_tail }} gather_lane ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.L ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR1 ; INC LR1 1 ; DEC LR7 1 ; BNE LR7 CR1 gather_chunk ;;
    SET LR2 {{ cr.minusone }} ; SET LR9 {{ cr.minusone }} ; SET LR7 {{ cr.chunks }} ;;
residual_chunk:
    SET LR3 {{ cr.minusone }} ; SET LR6 {{ cr.last_tail }} ; SET LR8 LR15 ;;
    INC LR6 2 ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.packed }} ;;
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
residual_lane:
    MULT.EE LR6 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.L ; INC LR3 1 ; INC LR6 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.tail }}.L ; INC LR2 1 ; DEC LR8 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BNE LR8 CR1 residual_lane ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR1 ; INC LR1 1 ; DEC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 residual_chunk ;;
    SET LR4 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR10 {{ cr.n }} ;;
dot_channel:
    INC LR4 1 ; SET LR2 {{ cr.minusone }} ; SET LR7 {{ cr.chunks }} ; LD.MULT R0 LR4 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.packed }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR7 1 ;;
dot_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.packed }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR1 dot_chunk ;;
    SUB LR4 LR4 {{ cr.chunks }} ; SET LR2 {{ cr.chunks }} ; SET LR7 {{ cr.chunks }} ;;
    DEC LR4 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
residual_dot:
    LD.MULT.CYCLIC LR2 {{ cr.packed }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR1 residual_dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 dot_channel ;;
    HALT ;;
{% elif false %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.minusone }} ;;
    SET LR10 {{ cr.n }} ;;
fast_channel:
    SET LR2 {{ cr.minusone }} ; SET LR4 LR6 ; SET LR7 {{ cr.chunks }} ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR3 {{ cr.minusone }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% for i in range(31) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% endfor %}
{% for group in range(3) %}
{% for i in range(32) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if not (group == 2 and i == 31) %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% endfor %}
    DEC LR7 1 ; BEQ LR7 CR0 fast_store ;;
fast_chunk:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 {{ cr.minusone }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% for group in range(4) %}
{% for i in range(32) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if not (group == 3 and i == 31) %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% else %} ; DEC LR7 1 ; BNE LR7 CR1 fast_chunk{% endif %} ;;
{% endfor %}
{% endfor %}
fast_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 fast_channel ;;
    HALT ;;
{% else %}
{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(count, label) %}
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% if count == 128 %}
{% for group in range(4) %}
{% for i in range(31) %}
    {{ mac(true) }}
{% endfor %}
{% if group < 3 %}
    {{ mac(true) }}
{% endif %}
{% endfor %}
    {{ mac(false, ' ; DEC LR7 1 ; BNE LR7 CR1 full_chunk') }}
{% elif count > 1 %}
{{ label }}_lane:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.last_tail ~ ' ' ~ label ~ '_lane') }}
    {{ mac(false) }}
{% else %}
    {{ mac(false) }}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.minusone }} ;;
    SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 CR0 ; SET LR9 {{ cr.width }} ;;
tile:
    SUB LR2 LR8 {{ cr.width }} ; SET LR4 LR6 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.chunks }} ;;
{% if k >= 128 %}
full_chunk:
    {{ chunk(128, 'full') }}
{% endif %}
{% if k % 128 %}
    {{ chunk(k % 128, 'partial') }}
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    {{ store(cr.full) }}
    INC LR8 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    HALT ;;
{% endif %}
