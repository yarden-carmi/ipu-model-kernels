    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR12 CR0 ;;
head:
    SET LR6 CR0 ;;
row:
    SET LR8 CR0 ;;
tile:
    ADD LR9 LR1 LR6 ; ADD LR10 LR2 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.arows }} ; ADD LR10 LR10 {{ cr.agap }} ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
reduce:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.arows }} ; BEQ LR11 CR1 reduce_last ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.agap }} ; DEC LR11 1 ; B reduce ;;
reduce_last:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR6 LR6 LR13 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.m }} next_head ;;
    BLT.S LR3 {{ cr.m }} row ;;
    B next_head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
next_head:
    SET LR3 CR0 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR15 ; ADD LR6 LR13 LR12 ;;
    BLT.S LR1 LR6 head ;;
    SET LR1 LR12 ; INC.MODP2 LR7 CR1 7 ; BNE LR7 CR0 head ;;
    INC LR12 1 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
