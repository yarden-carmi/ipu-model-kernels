    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% set n = (out0_d2 + 127) // 128 %}
{% if n <= 32 %}
{% macro product(ds, prefetch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1{% if prefetch %} ; LD.MULT R0 LR1 {{ cr.in1 }}{% endif %} ;;
{% endmacro %}
outer:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% for i in range(n) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ product(cr.tail ~ '.L' if loop.last else cr.full ~ '.L', not loop.last) }}
{% endfor %}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
{% else %}
outer:
    SET LR2 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; B chunk ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
