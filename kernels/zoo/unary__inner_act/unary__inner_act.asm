{% macro lut(base) %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ base }} LR7 ;;
{% endfor %}
{% endmacro %}

{% macro quotient(ds, prefetch, label) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR14 LR3 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if prefetch %}; ADD LR3 LR3 {{ cr.chunks }}{% endif %} ;;
    MULT.RC.VE LR6 {{ cr.negative_max }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 {% if prefetch %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 LR11 {{ label }}{% else %}; INC LR2 1 ; INC LR4 1{% endif %} ;;
{% endmacro %}

{% macro spatial(ds, label) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; ADD LR3 LR8 LR4 ; SET LR5 CR0 ;;
    MULT.VE LR0 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if out0_d1 > 1 %}
    INC LR5 1 ;;
{{ label }}:
    {{ quotient(ds, true, label) }}
{% endif %}
    {{ quotient(ds, false, label) }}
{% endmacro %}

    SET LR0 CR0 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR6 ;;
    {{ lut(cr.lut_reciprocal) }}
    SET LR2 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR4 CR0 ;;
{% if out0_d2 > 128 %}
    SET LR13 {{ cr.chunks }} ;;
    DEC LR13 1 ;;
chunk:
    {{ spatial(cr.full, 'full_channels') }}
    BLT.S LR4 LR13 chunk ;;
{% endif %}
    {{ spatial(cr.tail, 'tail_channels') }}
    ADD LR8 LR8 LR12 ; INC LR9 1 ;;
    BLT.S LR9 LR10 batch ;;
    HALT ;;
