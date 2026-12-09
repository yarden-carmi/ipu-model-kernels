{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR2 {{ cr.row_end }} loop{% endif %} ;;
{% endmacro %}
    SET LR3 CR0 ;;
batch:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if output_rows > 1 %}
loop:
    {{ add_row(cr.packed_mask, true) }}
{% endif %}
    {{ add_row(cr.tail, false) }}
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.batch_end }} batch ;;
    HALT ;;
