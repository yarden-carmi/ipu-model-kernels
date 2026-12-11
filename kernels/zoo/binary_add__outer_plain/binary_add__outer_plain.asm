{% macro fast(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR13 fast_loop{% endif %} ;;
{% endmacro %}
{% if out0_d1 > 128 and out0_d1 % 128 %}
group:
    SET LR5 CR0 ;;
full_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ fast('CR15.L', false) }}
    INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.normal_count }} full_loop ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ fast(cr.normal_tail ~ '.L', false) }}
    INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.group_count }} group ;;
    HALT ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
fast_loop:
    {{ fast(cr.normal_tail ~ '.L', true) }}
{% endif %}
    {{ fast(cr.normal_tail ~ '.L', false) }}
    HALT ;;
{% endif %}
