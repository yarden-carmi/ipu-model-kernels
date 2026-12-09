{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1{% if prefetch %} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ cr.penultimate }} loop{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 * out0_d2 // (128 // out0_d0) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
