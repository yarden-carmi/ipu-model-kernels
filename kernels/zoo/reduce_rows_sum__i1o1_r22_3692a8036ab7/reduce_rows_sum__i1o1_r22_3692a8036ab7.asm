{% macro sum_chunk(ds) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ ds }}.L
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ; MULT.RC.VE LR0 CR0 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.scalar }}.L ;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ CR0 {{ cr.before_last }} last ;;
chunk:
    # Consume the current slot while the load replaces it with the next row.
    {{ sum_chunk(cr.full) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.loop_limit }} chunk ;;
last:
    {{ sum_chunk(cr.tail) }} ; INC LR1 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
