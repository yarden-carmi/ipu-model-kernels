# The packed input view and packed output have the same physical row order.
# Add the folded constant in that order, then zero the unused packed rows.
{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR2 {{ cr.plane_active_penultimate }} active{% endif %} ;;
{% endmacro %}
plane:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (out0_d1 * out0_d2 + 127) // 128 > 1 %}
active:
    {{ add_row('CR15', true) }}
{% endif %}
    {{ add_row(cr.plane_tail, false) }}
{% if ((out0_d1 * out0_d2 + 127) // 128) < ((out0_d1 + 255) // 256) * out0_d2 * 2 %}
padding:
    SET LR4 LR1 ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR2 {{ cr.plane_last }} padding ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_count_last }} plane ;;
    HALT ;;
