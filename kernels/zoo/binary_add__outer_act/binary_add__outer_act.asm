{% macro row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.lane_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} loop{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR4 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
