    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 CR0 ; SET LR8 CR0 ;;
row:
    SET LR9 CR0 ;;
tile:
    ADD LR10 LR1 LR8 ; ADD LR11 LR3 LR9 ; SET LR15 {{ cr.k }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.arows }} ; ADD LR11 LR11 LR12 ; DEC LR15 1 ; BEQ LR15 CR1 store ;;
reduce:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.arows }} ; ADD LR11 LR11 LR12 ; DEC LR15 1 ; BNE LR15 CR1 reduce ;;
store:
    INC LR9 1 ;;
    BLT.S LR9 LR12 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC.MODP2 LR7 CR1 7 ; INC LR6 1 ;;
    BNE LR7 CR0 row_check ;;
    INC LR8 1 ;;
row_check:
    BLT.S LR6 {{ cr.m }} row ;;
    SET LR6 CR0 ; INC LR5 1 ; INC LR2 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SET LR10 {{ cr.k }} ;;
advance:
    ADD LR1 LR1 {{ cr.arows }} ; ADD LR3 LR3 LR12 ; DEC LR10 1 ; BNE LR10 CR1 advance ;;
    BLT.S LR2 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR2 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
