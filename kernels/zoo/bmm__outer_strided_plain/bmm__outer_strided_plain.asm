    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 128 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR1 ;;
row:
    SET LR9 CR0 ;;
tile:
    SET LR10 LR8 ; ADD LR11 LR2 LR9 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.arows }} ; ADD LR11 LR11 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; BEQ LR12 CR1 reduce_last ;;
reduce:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.arows }} ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; ADD LR11 LR11 {{ cr.tiles }} ; BNE LR12 CR1 reduce ;;
reduce_last:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
store:
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 LR3 row_check ;;
    SET LR7 CR0 ; INC LR8 1 ;;
row_check:
    BLT.S LR6 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR15 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
