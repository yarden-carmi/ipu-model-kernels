{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
row:
{% if (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% for i in range((out0_d2 + 127) // 128) %}
    {{ fast(cr.tail ~ '.L' if i == (out0_d2 + 127) // 128 - 1 else 'CR15.L', i < (out0_d2 + 127) // 128 - 1) }}
    {% endfor %}
    INC LR1 1 ;;
{% else %}
{% if out0_d2 // 128 > 0 %}
    SET LR2 CR0 ;;
full:
    {{ add('CR15.L') }}
    INC LR2 1 ;;
    {% if out0_d2 // 128 > 1 %}
    BLT.S LR2 {{ cr.chunks }} full ;;
    {% endif %}
{% endif %}
{% if out0_d2 % 128 %}
    {{ add(cr.tail ~ '.L') }}
{% endif %}
{% endif %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.total }} row ;;
    HALT ;;
