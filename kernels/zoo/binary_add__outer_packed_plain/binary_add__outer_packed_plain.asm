{% macro add(prefetch) %}
{% if out0_d0 <= 4 and out0_d2 % 32 == 0 %}
    {% set mask = cr.packed_mask ~ '.L' %}
{% else %}
    {% set mask = 'CR15.L' %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR14 loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 * ((out0_d2 + 31) // 32) * ((out0_d0 * 32 + 127) // 128) > 1 %}
loop:
    {{ add(true) }}
{% endif %}
    {{ add(false) }}
    HALT ;;
