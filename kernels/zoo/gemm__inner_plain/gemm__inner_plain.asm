{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR8 CR0 ; SET LR11 {{ cr.n }} ;;
channel:
    SET LR2 LR14 ; SET LR3 {{ cr.tiles }} ;;
tile:
    SET LR4 LR8 ; SET LR6 CR0 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    SET LR9 {{ cr.lanes }} ;;
    BNE LR3 CR1 rows ;;
    SET LR9 {{ cr.last_rows }} ;;
rows:
    SET LR4 LR8 ; SET LR10 {{ cr.chunks }} ;;
    INC LR4 3 ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR6 {{ f }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR6 {{ f }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR6 {{ f }} ; INC LR2 1 ; INC LR4 1 ; DEC LR10 1 ; BNE LR10 CR1 dot ;;
    INC LR6 1 ; DEC LR9 1 ; BNE LR9 CR1 rows ;;
    DEC LR3 1 ; BEQ LR3 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 LR13 ; DEC LR11 1 ; BNE LR11 CR1 channel ;;
    ADD LR14 LR14 {{ cr.batch_step }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
