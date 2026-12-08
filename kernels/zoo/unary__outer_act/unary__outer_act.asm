{% set ds = cr.active ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{# Scale both operands by 2^64 before inversion to keep tiny denominators normal. #}
{% macro row(half, more) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.inv }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.inv }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.active }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% if more %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 LR10 chunks ;;
{% endif %}
{% endmacro %}
{% macro lut(base) %}
    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
{{ lut(cr.lut_exp2) }}
    SET LR4 CR1 ; INC LR2 2 ; INC LR3 3 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.inv }} LR1 ;;
    SET LR1 CR0 ;;
{{ lut(cr.lut_reciprocal) }}
    INC LR13 128 ; INC LR14 128 ; DEC LR10 2 ; LD.MULT R1 LR1 {{ cr.inv }} ;;
    DEC LR9 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
column:
    MULT.EE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.inv }} LR0 ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ q }} {{ cr.inv }} LR4 ; LD.MULT R0 LR0 {{ cr.inv }} ; SET LR7 LR6 ; SET LR8 CR0 ;;
    {# Split the Newton-refined reciprocal into y and y*(1-b*y). #}
    MULT.VE LR14 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.inv }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.inv }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.inv }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.inv }} LR2 ;;
    LD.MULT.CYCLIC LR2 {{ cr.inv }} LR13 ; BLT.S LR10 CR0 tail ;;
chunks:
{{ row('L', true) }}
tail:
{{ row('H', false) }}
    INC LR5 1 ; INC LR7 1 ; BLT.S LR5 LR9 advance ;;
    HALT ;;
advance:
    SET LR6 LR7 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BEQ LR0 LR0 column ;;
