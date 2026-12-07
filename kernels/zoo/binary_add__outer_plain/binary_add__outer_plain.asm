    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ; INC LR7 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR7 ; INC LR8 2 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR8 ; INC LR9 3 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR9 ; INC LR7 3 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop{% endif %} ;;
{% endmacro %}
{% if out0_d0 * out0_d1 * out0_d3 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
