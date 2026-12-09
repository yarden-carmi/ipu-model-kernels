    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR0 CR0 ;;
head:
    SET LR8 CR0 ; SET LR2 CR0 ; SET LR7 LR1 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR11 LR7 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR11 LR11 {{ cr.arows }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
reduce:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.arows }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; BGT.S LR12 CR1 reduce ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ; INC.MODP2 LR2 CR1 7 ;;
    BEQ LR2 CR0 row_wrap ;;
row_check:
    BLT.S LR8 {{ cr.n }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR15 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 {{ cr.agap }} ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
row_wrap:
    INC LR7 1 ; B row_check ;;
done:
    HALT ;;
