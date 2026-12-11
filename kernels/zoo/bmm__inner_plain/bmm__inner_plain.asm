    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 LR1 ;;
row:
    SET LR8 CR0 ;;
tile:
    ADD LR9 LR2 LR8 ; SET LR10 LR7 ; SET LR11 CR0 ;;
    SET LR12 {{ cr.k }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
next:
    INC.MODP2 LR11 CR1 7 ; ADD LR9 LR9 {{ cr.tiles }} ;;
    BNE LR11 CR0 loaded ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
loaded:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ; BGT.S LR12 CR1 next ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR7 LR7 {{ cr.arows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    SET LR1 LR7 ; ADD LR2 LR9 {{ cr.tiles }} ; INC LR5 1 ;;
    SUB LR2 LR2 LR8 ;;
    INC LR2 1 ;;
    BLT.S LR5 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
