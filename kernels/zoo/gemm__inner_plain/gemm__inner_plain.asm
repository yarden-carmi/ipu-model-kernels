{# Intermediate stores preserve the chain's quantization and the split-precision rsqrt refinement. #}
{% set chunks = (s0_k + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR12'] %}
{% macro dot(count, next, branch='', tail=false) %}
{% for j in range(count) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.tail ~ '.H' if tail and loop.last else full }} {{ qi }} ; AGG.SUM LR3 {{ cr.tail ~ '.H' if tail and loop.last else full }}{% if j == 0 %} ; INC LR3 1{% endif %}{% if not loop.last or next %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% endif %}{% if loop.last %}{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro group(count, tag, more=false, tail=false) %}
{{ tag }}:
{% for j in range(count) %}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ slots[j] }}{% if loop.first %} ; SET LR3 CR0 ; SET LR14 LR13{% endif %} ;;
{% endfor %}
    DEC LR3 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ; BEQ LR14 CR0 {{ tag }}_last ;;
{{ tag }}_channel:
    {{ dot(count, true, ' ; DEC LR14 1 ; BNE LR14 CR1 ' ~ tag ~ '_channel', tail) }}
{{ tag }}_last:
    {{ dot(count, false, (' ; DEC LR9 1 ; BNE LR9 CR1 ' ~ tag) if more else '', tail) }}
{% endmacro %}
{% macro store(ds) %}
    SET LR3 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD ;;
    SET LR3 {{ cr.tiles }} ;;
    SUB LR3 LR3 LR6 ;;
    INC LR3 8 ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR3 ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR8 CR0 ;;
    ADD LR11 LR1 LR1 ; SET LR10 {{ cr.s0_m }} ; DEC LR8 1 ;;
    ADD LR12 LR11 LR1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; INC LR5 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR13 CR0 ; BNE LR6 CR1 full_tile ;;
    INC LR13 {{ (s0_n - 1) % 128 + 1 }} ; B tile_ready ;;
full_tile:
    INC LR13 128 ;;
tile_ready:
    DEC LR13 1{% if chunks >= 4 %} ; SET LR9 CR0{% endif %} ;;
{% if chunks >= 4 %}
    INC LR9 {{ chunks // 4 }} ;;
    {{ group(4, 'full_group', chunks >= 8) }}
{% endif %}
{% if chunks % 4 %}
    {{ group(chunks % 4, 'tail_group', false, s0_k % 128 != 0) }}
{% endif %}
    BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }}
    DEC LR6 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    SET LR15 LR2 ;;
{% for i in range(3) %}
    SET LR4 CR0 ; SET LR3 CR0 ;;
    INC LR4 {{ 2 * tiles + i }} ; INC LR3 {{ 5 + i }} ; LD.MULT R0 LR4 {{ cr.weight }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR3 ;;
{% endfor %}
    SET LR3 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    INC LR3 128 ;;
{% for i in range(tiles) %}
    SET LR4 CR0 ;;
    INC LR4 {{ 8 + i }} ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {% if loop.last %}{{ cr.tail }}.L{% else %}{{ full }}{% endif %} {{ cr.qf_out0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {% if loop.last %}{{ cr.tail }}.L{% else %}{{ full }}{% endif %} ;;
{% endfor %}
    SET LR4 CR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    INC LR4 5 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    SET LR4 CR0 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    INC LR4 6 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    DEC LR8 2 ; SET LR4 CR0 ;; INC LR4 7 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ADD LR9 LR3 LR3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ;;
{% if tiles > 1 %}    DEC LR5 {{ tiles - 1 }} ;;{% endif %}
{% for i in range(tiles) %}
    SET LR4 CR0 ;;
    INC LR4 {{ 8 + i }} ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    SET LR4 CR0 ;;
    INC LR4 {{ i }} ; LD.MULT R0 LR4 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 {{ tiles }} ; LD.MULT R0 LR4 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail }}.L{% else %}{{ full }}{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if not loop.last %}    INC LR5 1 ;;{% endif %}
{% endfor %}
    SET LR8 LR15 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
