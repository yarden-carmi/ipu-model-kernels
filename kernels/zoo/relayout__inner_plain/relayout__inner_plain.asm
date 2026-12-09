{% macro group(mask) %}
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    {% if in0_d3 <= 128 %}
flat:
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; BLT.S LR0 {{ cr.flat_last }} flat ;;
    {% else %}
plane:
    SET LR3 CR0 ;;
    {% if in0_d3 > 128 %}
chunks:
    {{ group(cr.active) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks }} chunks ;;
    {% endif %}
    {{ group(cr.single_tail) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.groups_last }} plane ;;
    {% endif %}
    HALT ;;
