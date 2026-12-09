{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d2 % 4 != 0 %}
channel:
    SET LR5 CR0 ;;
    INC LR5 1 ;;
{% if out0_d2 > 4 %}
group:
{% for i in range((4 * out0_d3 + 127) // 128) %}
    {{ row(cr.tail ~ '.L') }}
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group ;;
{% endif %}
{% for i in range((4 * out0_d3 + 127) // 128) %}
    {{ row(cr['last' ~ i] ~ '.L') }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
{% elif out0_d0 * out0_d1 * ((out0_d2 + 3) // 4) * ((4 * out0_d3 + 127) // 128) > 1 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_row{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_row:
    {{ fast(true) }}
    {{ fast(false) }}
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
outer:
    {{ row(cr.tail ~ '.L') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.limit }} outer ;;
    HALT ;;
{% endif %}
