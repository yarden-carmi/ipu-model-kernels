{% set segments = (4 * out0_d3 + 127) // 128 %}
{% macro row(mask) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR7 CR0 ;;
channel:
    SET LR8 CR0 ;;
{% if (out0_d2 + 3) // 4 > 1 %}
group:
    {% for i in range(segments) %}
    {{ row(cr.full ~ '.L' if i == segments - 1 else 'CR15.L') }}
    {% endfor %}
    INC LR8 1 ; BLT.S LR8 {{ cr.group_limit }} group ;;
{% endif %}
    {% for i in range(segments) %}
    {% set valid = ((out0_d2 - 1) % 4 + 1) * out0_d3 - i * 128 %}
    {% if valid >= 128 %}
    {{ row('CR15.L') }}
    {% elif valid > 0 %}
    {{ row(cr.tail ~ '.L') }}
    {% else %}
    {{ row(cr.empty ~ '.L') }}
    {% endif %}
    {% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.channels }} channel ;;
    HALT ;;
