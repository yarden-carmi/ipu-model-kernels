{% macro compute(ia, oa) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ia }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ oa }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}

    SET LR13 CR0 ;;
    DEC LR13 1 ;;
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
    SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S {{ cr.penultimate }} CR0 tail ;;
row:
    {{ compute(cr.input_active, cr.output_active) }}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.penultimate }} row ;;
tail:
    {{ compute(cr.tail_active, cr.tail_active) }}
    HALT ;;
