{% macro row(mask, zero=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
channel:
{% if out0_d2 // 3 > 0 %}
    SET LR2 CR0 ;;
group:
{% for i in range((3 * out0_d3 + 127) // 128) %}
    {{ row(cr.fulltail ~ '.L' if i == (3 * out0_d3 - 1) // 128 else 'CR15.L') }}
{% endfor %}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
{% endif %}
{% if out0_d2 % 3 != 0 %}
{% set valid = (out0_d2 % 3) * out0_d3 %}
{% for i in range((3 * out0_d3 + 127) // 128) %}
    {{ row(cr.empty ~ '.L' if valid <= i*128 else ('CR15.L' if valid >= (i+1)*128 else cr.edgetail ~ '.L'), valid <= i*128) }}
{% endfor %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.channels }} channel ;;
    HALT ;;
