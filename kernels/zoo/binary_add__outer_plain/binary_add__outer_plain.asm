    LD.LUT 0 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR2 128 ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; SET LR4 {{ cr.store_start }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro row(last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; {% if last %}HALT{% else %}LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.loop_bound }} loop{% endif %} ;;
{% endmacro %}
{% if rows > 1 %}
loop:
    {{ row() }}
{% endif %}
    {{ row(true) }}
