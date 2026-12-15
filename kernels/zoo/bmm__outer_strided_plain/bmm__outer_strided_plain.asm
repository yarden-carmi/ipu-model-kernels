    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR5 ; ADD LR8 LR1 LR6 ; SET LR9 CR0 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR4 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ; ADD LR7 LR7 {{ cr.astep }} ; ADD LR8 LR8 {{ cr.tiles }} ;;
    BEQ LR9 {{ cr.k }} store ;;
reduction:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR4 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; ADD LR7 LR7 {{ cr.astep }} ; ADD LR8 LR8 {{ cr.tiles }} ;;
    BLT.S LR9 {{ cr.k }} reduction ;;
store:
    INC LR6 1 ;;
    BNE LR6 {{ cr.tiles }} fullstore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ntail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B nextrow ;;
fullstore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
nextrow:
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR1 LR1 LR15 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR2 {{ cr.b }} nextbatch ;;
    HALT ;;
nextbatch:
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR4 LR10 batch ;;
    SET LR4 CR0 ; ADD LR0 LR0 {{ cr.batcharows }} ; B batch ;;
