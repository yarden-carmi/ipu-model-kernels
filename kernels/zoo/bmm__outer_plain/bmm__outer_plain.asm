    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR0 ;;
row:
    SET LR9 CR0 ;;
column:
    SET LR10 LR8 ; ADD LR11 LR1 LR9 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR15 ; ADD LR10 LR10 {{ cr.astride }} ;;
    ADD LR11 LR11 {{ cr.ntiles }} ; BEQ LR12 CR1 single ;;
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.in0 }} ; DEC LR12 1 ;;
dot:
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR15 ; ADD LR10 LR10 {{ cr.astride }} ; BEQ LR12 CR1 last ;;
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.ntiles }} ; DEC LR12 1 ; B dot ;;
last:
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.ntiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B nextrow ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B advance_column ;;
advance_column:
    INC LR2 1 ; B column ;;
nextrow:
    INC LR6 1 ; INC LR7 1 ; INC LR2 1 ;;
    BLT.S LR6 {{ cr.m }} row_check ;;
    B nexthead ;;
row_check:
    INC.MODP2 LR7 CR0 7 ;;
    BNE LR7 CR0 row ;;
    INC LR8 1 ; B row ;;
nexthead:
    ADD LR1 LR1 {{ cr.bhead }} ; ADD LR0 LR0 {{ cr.atiles }} ; INC LR3 1 ;;
    INC LR4 1 ;;
    BNE LR4 {{ cr.in1_d1 }} head_check ;;
    SET LR4 CR0 ; ADD LR0 LR0 LR14 ;;
head_check:
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
