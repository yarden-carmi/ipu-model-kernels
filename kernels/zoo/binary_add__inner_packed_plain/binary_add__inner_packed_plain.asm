{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ;;
channel:
{% if out0_d2 > 9 %}
    SET LR5 CR0 ;;
group:
{% for i in range((9 * out0_d3 + 127) // 128) %}
    {{ row(cr.group_mask ~ '.L' if i == (9 * out0_d3 + 127) // 128 - 1 else cr.full ~ '.L') }}
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group ;;
{% endif %}
{% set valid = ((out0_d2 - 1) % 9 + 1) * out0_d3 %}
{% for i in range((9 * out0_d3 + 127) // 128) %}
    {{ row(cr.zero_mask ~ '.L' if i * 128 >= valid else (cr.tail_mask ~ '.L' if (i + 1) * 128 >= valid else cr.full ~ '.L')) }}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.channels }} channel ;;
    HALT ;;
