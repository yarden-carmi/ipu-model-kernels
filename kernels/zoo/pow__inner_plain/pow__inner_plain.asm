{% macro row(ds) %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer_loop:
    SET LR3 CR0 ;;
    INC LR3 1 ;;
    BGE.S LR3 {{ cr.chunks }} last_row ;;
inner_loop:
    {{ row(cr.full) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} inner_loop ;;
last_row:
    {{ row(cr.tail) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.outer }} outer_loop ;;
    HALT ;;
