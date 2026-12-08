{# The input view and output layout have the same physical row order. #}
{% macro add_row(mask, prefetch, branch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %} {{ branch }} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * ((out0_d2 + 1) // 2) > 1 %}
loop:
    {{ add_row(cr.packed_mask, true, '; BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row(cr.packed_mask, false, '') }}
    HALT ;;
