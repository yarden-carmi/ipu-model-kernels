{# The view swaps axes 1 and 2, but the two physical layouts agree on
   row, chunk and lane order. ReLU also preserves zero padding. #}
{% macro store_row() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endmacro %}

    SET LR2 {{ cr.minus_one }} ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.last_row }} row ;;
    BEQ LR3 CR0 tail ;;
row:
    {{ store_row() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.penultimate }} row ;;
tail:
    {{ store_row() }} ; INC LR2 1 ;;
    HALT ;;
