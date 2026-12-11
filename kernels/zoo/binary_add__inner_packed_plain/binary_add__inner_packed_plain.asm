{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if broadcast == 'scalar' %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR2 128 ;;
    SET LR3 CR0 ;;
{% if broadcast == 'scalar' %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR5 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ;;
{% endif %}
group:
{% set count = (2 * out0_d3 + 127) // 128 %}
{% if count <= 32 %}
{% for i in range(count - 1) %}
    {{ row('CR15.L') }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunks:
    {{ row('CR15.L') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.group_row_last }} chunks ;;
{% endif %}
    {{ row(cr.group_tail ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_last }} group ;;
    HALT ;;
