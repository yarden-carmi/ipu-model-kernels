{% macro group(label, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{ limit }} ;;
{{ label }}_row:
    SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.coeff }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR6 LR8 {{ label }}_store ;;
{{ label }}_pixel:
    LD.MULT R0 LR3 {{ cr.coeff }} ; SET LR5 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_ds }}.L ; SET LR2 LR9 ; INC LR5 1 ;;
    {% for chunk in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full_ds }}.L ; INC LR5 1 ;;
    {% endfor %}
    ADD LR9 LR9 {{ cr.pitch }} ; INC LR6 1 ; INC LR4 1 ;;
    SET LR2 CR0 ; BEQ LR6 LR8 {{ label }}_store ;;
    INC LR2 128 ;;
    BLT.S LR4 LR2 {{ label }}_pixel ;;
{{ label }}_store:
    {% set pixels = ((out0_d2 % 4 or 4) if label == 'last' else 4) * out0_d3 %}
    {% if pixels % 128 %}
    {% if pixels < 128 %}
    BEQ LR7 CR0 {{ label }}_tail ;;
    {% else %}
    SET LR2 CR0 ;;
    INC LR2 {{ pixels // 128 }} ;;
    BEQ LR7 LR2 {{ label }}_tail ;;
    {% endif %}
    {% if pixels < 128 %}
    B {{ label }}_zero ;;
    {% elif (pixels // 128 + 1) < 2 * ((4 * out0_d3 + 255) // 256) %}
    BLT.S LR2 LR7 {{ label }}_zero ;;
    {% endif %}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR7 1 ;;
    INC LR11 1 ; SET LR2 CR0 ;;
    INC LR2 {{ 2 * ((4 * out0_d3 + 255) // 256) }} ;;
    BLT.S LR7 LR2 {{ label }}_row ;;
    {% if pixels % 128 %}
    B {{ label }}_done ;;
{{ label }}_tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last_tail_ds if label == 'last' else cr.full_tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR7 1 ;;
    INC LR11 1 ; SET LR2 CR0 ;;
    INC LR2 {{ 2 * ((4 * out0_d3 + 255) // 256) }} ;;
    BLT.S LR7 LR2 {{ label }}_row ;;
    B {{ label }}_done ;;
{{ label }}_zero:
    ACTIVATE.QUANTIZE {{ act_out0 }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR7 1 ;;
    INC LR11 1 ; SET LR2 CR0 ;;
    INC LR2 {{ 2 * ((4 * out0_d3 + 255) // 256) }} ;;
    BLT.S LR7 LR2 {{ label }}_row ;;
{{ label }}_done:
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR3 CR0 ;;
channel:
    SET LR9 LR13 ; SET LR1 CR0 ;;
{% if out0_d2 > 4 %}
group_loop:
    INC LR1 1 ;;
    BEQ LR1 {{ cr.groups }} last_group ;;
    {{ group('full', cr.group_pixels) }}
    B group_loop ;;
last_group:
{% endif %}
    {{ group('last', cr.last_pixels) }}
    ADD LR3 LR3 {{ cr.coeff_stride }} ; INC LR10 1 ;;
    BLT.S LR10 LR14 channel ;;
    ADD LR13 LR13 {{ cr.batch_pixels }} ; INC LR12 1 ;;
    BLT.S LR12 LR15 batch ;;
    HALT ;;
