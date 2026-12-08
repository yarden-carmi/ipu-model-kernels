    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ; SET LR15 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR11 LR7 ; ADD LR9 LR2 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR11 LR11 {{ cr.arows }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
reduce:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.arows }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; BNE LR12 CR1 reduce ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR8 1 ; INC LR15 1 ;;
    INC LR4 1 ;;
    BNE LR15 LR14 rowcheck ;;
    SET LR15 CR0 ; INC LR7 1 ;;
rowcheck:
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.brows }} ;
    ADD LR2 LR2 {{ cr.bstep }} ;
    B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
