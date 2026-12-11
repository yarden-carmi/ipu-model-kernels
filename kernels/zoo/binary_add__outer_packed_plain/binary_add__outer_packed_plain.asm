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
{# Gather the channel lane from each pixel into an output row. #}
{% macro gather(label, count, mask) %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ count }} ;;
{{ label }}_element:
    LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR4 1 ; INC LR7 1 ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.pack_and_one }}.H ;;
    INC LR5 1 ; ADD LR6 LR6 {{ cr.channels }} ; BLT.S LR7 {{ cr.pack_and_one }}.L {{ label }}_packed ;;
    SET LR7 CR0 ; SET LR6 LR9 ; INC LR12 1 ;;
{{ label }}_packed:
    BLT.S LR4 {{ cr.width }} {{ label }}_same_row ;;
    SET LR4 CR0 ; SET LR7 CR0 ; SET LR6 LR9 ;;
{% if in0_d3 % (128 // in0_d1) %}
    INC LR12 1 ;;
{% endif %}
{{ label }}_same_row:
    BLT.S LR5 LR14 {{ label }}_element ;;
{% if broadcast != 'scalar' %}
    LD.MULT R1 LR3 {{ cr.operand }} ;;
{% endif %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {% if broadcast == 'scalar' %}{{ cr.qf_in0 }}{% else %}{{ cr.qf_operand }}{% endif %}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR11 CR0 ; SET LR13 CR0 ;;
group:
    SET LR12 LR11 ; SET LR6 LR9 ; SET LR7 CR0 ;;
    SET LR4 CR0 ;;
{% set count = (2 * out0_d3 + 127) // 128 %}
{% for i in range(count) %}
    {{ gather('g' ~ i, [128, 2 * out0_d3 - 128 * i] | min, cr.group_tail ~ '.L' if loop.last else 'CR15.L') }}
{% endfor %}
    INC LR11 {{ 2 * ((in0_d3 + (128 // in0_d1) - 1) // (128 // in0_d1)) }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.half_height }} group ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    HALT ;;
