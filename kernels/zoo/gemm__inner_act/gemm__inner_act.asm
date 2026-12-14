{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 CR0 ;;
row:
    SET LR15 CR0 ; SET LR9 CR0 ;;
tile:
    ADD LR4 LR15 {{ cr.bias_offset }} ;;
    {{ load() }} ;;
{% for d in range(digits) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }}{% if not loop.last %} ; {{ load() }}{% endif %} ;;
{% endfor %}
    SET LR4 LR15 ; SET LR2 LR10 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
    {{ load() }} ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% set count = [128, k - chunk * 128] | min %}
{% if count > 1 %}
    SET LR7 CR0 ;;
    INC LR7 {{ count - 1 }} ;;
lane_{{ chunk }}:
{% for d in range(digits) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }}{% if loop.last %} ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{ chunk }}{% endif %} ;;
{% endfor %}
{% else %}
{% for d in range(digits) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
{% endfor %}
{% endif %}
{% endfor %}
    BEQ LR9 {{ cr.channel_last }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR9 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.normal_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR10 LR10 {{ cr.plane }} ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} row ;;
    HALT ;;
