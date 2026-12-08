    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR1 LR12 ; SET LR3 CR0 ; SET LR14 CR0 ;;
row:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR1 ; ADD LR6 LR2 LR4 ; SET LR7 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.k }} single ;;
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.astride }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; BLT.S LR7 {{ cr.k }} reduce ;;
    B last ;;
reduce:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.astride }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; BLT.S LR7 {{ cr.k }} reduce ;;
last:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR3 1 ; INC LR14 1 ;;
    INC LR10 1 ;;
    BNE LR14 LR15 row_check ;;
    SET LR14 CR0 ; INC LR1 1 ;;
row_check:
    BLT.S LR3 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR11 1 ; ADD LR12 LR12 LR9 ;;
    INC LR13 1 ;;
    BNE LR13 LR8 head_check ;;
    SET LR13 CR0 ; ADD LR12 LR12 {{ cr.askip }} ;;
head_check:
    BLT.S LR11 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
