    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
tile:
    SET LR7 LR1 ; ADD LR8 LR2 LR6 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.k }} ;;
    SET LR11 LR15 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
    BEQ LR10 LR11 chunk512 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    BEQ LR10 CR1 single ;;
    BLT.S LR15 LR10 generic_first ;;
    DEC LR9 1 ; DEC LR10 2 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ; BEQ LR10 CR0 fast_last ;;
    DEC LR10 1 ;;
fast_loop:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ; BLT.S LR9 LR10 fast_loop ;;
fast_last:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; B store ;;
generic_first:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR10 1 ;;
loop:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR9 1 ;;
    BLT.S LR9 LR15 ready ;;
    SET LR9 CR0 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
ready:
    BEQ LR10 CR1 last ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR10 1 ; B loop ;;
last:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    B store ;;
chunk512:
    SET LR11 CR0 ; SET LR10 CR0 ;;
    INC LR10 125 ;;
chunk512_next:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; DEC LR9 1 ;;
    BNE LR11 CR0 chunk512_loop ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR9 1 ; ADD LR8 LR8 {{ cr.tiles }} ;;
chunk512_loop:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR9 1 ; ADD LR8 LR8 {{ cr.tiles }} ; BLT.S LR9 LR10 chunk512_loop ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR7 1 ; INC LR11 1 ;;
    ADD LR8 LR8 {{ cr.tiles }} ; BLT.S LR11 {{ cr.arows }} chunk512_next ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    INC LR4 1 ; BLT.S LR6 {{ cr.tiles }} tile ;;
    ADD LR1 LR1 {{ cr.arows }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
