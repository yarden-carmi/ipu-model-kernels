    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR8 CR0 ;;
tile:
    ADD LR9 LR1 LR6 ; ADD LR10 LR2 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.arows }} ; ADD LR10 LR10 {{ cr.agap }} ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    DEC LR11 1 ; BEQ LR11 CR0 last ;;
reduce:
    ADD LR9 LR9 {{ cr.arows }} ; ADD LR10 LR10 {{ cr.agap }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; BGT.S LR11 CR0 reduce ;;
last:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR7 LR7 {{ cr.in0_d0 }} ; INC LR3 1 ;;
    BEQ LR3 {{ cr.m }} next_head ;;
    BLT.S LR7 LR13 row ;;
    SET LR7 CR0 ; INC LR6 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    B next_head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
next_head:
    SET LR3 CR0 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR15 ; B head ;;
done:
    HALT ;;
