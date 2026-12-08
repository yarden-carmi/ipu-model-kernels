    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
head:
    SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
tile:
    SET LR7 LR1 ; ADD LR8 LR1 {{ cr.keyoff }} ; SET LR9 {{ cr.k }} ;;
    SET LR10 LR5 ; SET LR11 CR0 ;;
    BEQ LR6 CR0 tile_ready ;;
    INC LR11 64 ;;
tile_ready:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR11 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.rowstep }} ; ADD LR8 LR8 {{ cr.rowstep }} ; DEC LR9 1 ;;
    BEQ LR9 CR0 store ;;
reduce:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR11 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.rowstep }} ; ADD LR8 LR8 {{ cr.rowstep }} ; DEC LR9 1 ; BNE LR9 CR1 reduce ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    ADD LR1 LR1 {{ cr.k }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    B tile ;;
