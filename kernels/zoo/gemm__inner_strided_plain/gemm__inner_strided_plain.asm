    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
batch:
    SET LR3 CR0 ; SET LR11 LR2 ;;
segment:
    SET LR4 CR0 ;;
row:
    SET LR9 CR0 ; SET LR10 CR0 ;;
tile:
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ; SET LR5 LR11 ; SET LR6 LR10 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; SET LR7 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
dot:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; ADD LR5 LR5 {{ cr.stride }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR7 {{ cr.kval }} dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR9 1 ; ADD LR10 LR10 {{ cr.wstride }} ; BLT.S LR9 {{ cr.ntiles }} tile ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.lanes }} row ;;
    INC LR11 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.segments }} segment ;;
    ADD LR2 LR2 {{ cr.batch }} ; INC LR1 1 ; BLT.S LR1 {{ cr.batches }} batch ;;
    HALT ;;
