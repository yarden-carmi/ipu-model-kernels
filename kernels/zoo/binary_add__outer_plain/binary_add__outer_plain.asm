    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR2 LR1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% if rows > 1 %}
loop:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
