    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR15 LR2 ; LD.MULT R0 LR11 {{ cr.in1 }} ; SET LR13 CR0 ;;
    INC LR13 64 ;;
    BEQ LR12 LR13 fast64 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
reduce:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 loaded ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
loaded:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 reduce ;;
    B store ;;
fast64:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR12 2 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
fast_loop:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR12 1 ; BNE LR12 CR1 fast_loop ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.brows }} ; INC LR8 1 ;;
    INC LR4 1 ;;
    BLT.S LR8 {{ cr.n }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ;;
normalize:
    BLT.S LR2 LR14 head ;;
    DEC LR2 128 ; INC LR1 1 ;;
    BLT.S LR2 LR14 head ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
