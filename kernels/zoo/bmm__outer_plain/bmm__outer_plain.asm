    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 LR15 ; SET LR5 LR13 ;;
head:
    SET LR6 CR15 ;;
column:
    SET LR7 CR8 ; SET LR8 CR0 ;;
tile:
    ADD LR9 LR1 LR8 ; SET LR10 LR5 ; SET LR11 LR0 ;;
    SET LR12 CR14 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR2 ;;
    MULT.RC.VE LR2 LR11 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.mt }} ; DEC LR12 1 ;;
    INC LR11 4 ;;
reduce:
    BEQ LR12 CR0 store ;;
    BLT.S LR11 {{ cr.limit }} no_wrap ;;
    DEC LR11 128 ; INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
no_wrap:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR2 ;;
    MULT.RC.VE LR2 LR11 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.mt }} ; DEC LR12 1 ;;
    INC LR11 4 ; B reduce ;;
store:
    BNE LR7 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; INC LR8 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
    ADD LR5 LR5 {{ cr.kt }} ; DEC LR6 1 ;;
    BNE LR6 CR0 column ;;
    ADD LR1 LR1 {{ cr.astep }} ; DEC LR4 1 ;;
    BNE LR4 CR0 head ;;
    INC LR0 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 batch ;;
    HALT ;;
