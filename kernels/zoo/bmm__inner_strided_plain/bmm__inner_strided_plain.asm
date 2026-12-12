    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR13 LR15 ;;
    DEC LR13 1 ;;
head:
    SET LR11 CR0 ;;
row:
    SET LR6 CR0 ;;
tile:
    SET LR7 LR1 ; SET LR8 LR2 ; ADD LR9 LR3 LR6 ;;
    SET LR10 {{ cr.k }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
next:
    INC.MODP2 LR8 CR1 7 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; BEQ LR8 LR13 wrap ;;
loaded:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; BNE LR10 CR1 next ;;
    B store ;;
wrap:
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; B loaded ;;
store:
    INC LR6 1 ;;
    BEQ LR6 {{ cr.tiles }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 no_wrap ;;
    INC LR7 1 ;;
no_wrap:
    SET LR1 LR7 ; SET LR2 LR8 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.bhead }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.b }} head ;;
    HALT ;;
