    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ;;
tile:
    SET LR6 LR0 ; ADD LR7 LR1 LR5 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{ cr.k }} ; SET LR11 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR11 LR8 0 LR11 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
next:
    ADD LR7 LR7 {{ cr.tiles }} ; INC LR9 1 ; INC LR6 1 ;;
    BLT.S LR9 {{ cr.in0_d4 }} load ;;
    SET LR9 CR0 ; SUB LR6 LR6 {{ cr.in0_d4 }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.lanes }} load ;;
    SET LR8 CR0 ; ADD LR6 LR6 {{ cr.in0_d4 }} ;;
load:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR11 LR8 0 LR11 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ;;
    BNE LR10 CR0 next ;;
store:
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR0 LR0 {{ cr.arows }} ; INC LR4 1 ;;
    INC LR2 1 ; BLT.S LR4 {{ cr.m }} row ;;
    ADD LR1 LR7 {{ cr.tiles }} ;;
    SUB LR1 LR1 LR5 ;;
    INC LR1 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} batch ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
