{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR15 {{ cr.batches }} ;;
batch:
    SET LR14 {{ cr.batch_rows }} ; SET LR11 CR0 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR10 {{ cr.k }} ; SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.step }} ; DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR10 CR1 dot ;;
    DEC LR9 1 ; DEC LR4 1 ; BEQ LR9 CR1 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR11 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    BLT.S LR11 {{ cr.lanes }} row ;;
    SET LR11 CR0 ; INC LR8 1 ; B row ;;
next_batch:
    ADD LR8 LR8 {{ cr.batch_step }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
