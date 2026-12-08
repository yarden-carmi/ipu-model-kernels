{# The input view and output layout have the same physical row order. #}
{% macro add_row(mask, prefetch, branch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %} {{ branch }} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if active_rows > 1 %}
loop:
    {{ add_row(cr.packed_mask, true, '; BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row(cr.packed_mask, false, '') }}
{% if output_rows > active_rows %}
    SET LR2 CR0 ;;
clear:
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR7 clear ;;
{% endif %}
    HALT ;;
