{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR3 loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d3 * ((out0_d2 + ([1, 128 // out0_d1] | max) - 1) // ([1, 128 // out0_d1] | max)) * ((out0_d1 * ([1, 128 // out0_d1] | max) + 127) // 128) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
