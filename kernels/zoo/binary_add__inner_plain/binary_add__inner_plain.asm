{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ lr.fast_limit }} loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
