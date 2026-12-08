    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 {{ cr.batches }} ;;
    SET LR14 CR0 ;;
batch:
    SET LR11 {{ cr.width }} ;;
column:
    SET LR12 {{ cr.height }} ; SET LR13 CR0 ;;
pixel:
    SET LR6 {{ cr.tiles }} ; SET LR7 CR0 ;;
tile:
    SET LR4 LR7 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR5 ; SET LR3 {{ cr.kval }} ; INC LR4 1 ;;
reduction:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; ADD LR2 LR2 {{ cr.channel_step }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; DEC LR3 1 ; BNE LR3 CR1 reduction ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; SET LR7 LR4 ;;
    INC LR14 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 pixel ;;
    INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 column ;;
    ADD LR5 LR5 {{ cr.batch_rest }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
