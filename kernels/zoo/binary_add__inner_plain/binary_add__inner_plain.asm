{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.in1 }} ; INC LR5 1{% if prefetch %} ; INC LR4 1{% endif %} ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if prefetch %} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR4 {{ cr.rows }} loop{% endif %} ;;
{% endmacro %}

    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR5 1 ;;
    BLT.S LR4 {{ cr.rows }} loop ;;
    B final ;;
loop:
    {{ add_row(true) }}
final:
    {{ add_row(false) }}
    HALT ;;
