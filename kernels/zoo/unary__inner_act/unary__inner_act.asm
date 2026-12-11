{% macro lut(base) %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}
{# Store the negated, capped magnitude. LR8 selects the unit in R1. #}
{% macro clamp(ds, offset) %}
    LD.MULT.CYCLIC {{ offset }} {{ cr.scalar }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR8 {{ cr.bound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} {{ offset }} ;;
{% endmacro %}
{% macro product(ds) %}
    {# Split the signs so an out-of-range magnitude cannot set the scratch
       scale for the opposite sign before that sign is capped. #}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR7 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR9 ;;
    {{ clamp(ds, 'LR7') }}
    {{ clamp(ds, 'LR9') }}
    LD.MULT.CYCLIC LR7 {{ cr.scalar }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.scalar }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    INC LR8 128 ; INC LR6 2 ; INC LR7 1 ;;
    INC LR9 3 ;;
    {{ lut(cr.lut_exp2) }}
    {# The accumulator starts at zero; exp2 supplies the unit for the clamp. #}
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR6 ; SET LR13 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    {{ lut(cr.lut_reciprocal) }}
    {# Scale before reciprocating so the scalar and the unbounded product
       fit; restore the scale only after clamping both signs. #}
    MULT.EE LR0 {{ cr.up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ; LD.MULT R1 LR6 {{ cr.scalar }} ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
row:
    SET LR3 CR0 ;;
{% if out0_d1 > 128 %}
chunk:
    {{ product(cr.full) }}
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 LR14 chunk ;;
{% endif %}
    {{ product(cr.tail) }}
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
