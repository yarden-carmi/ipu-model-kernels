    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR12 CR0 ;;
row:
    SET LR8 CR0 ;;
tile:
    SET LR9 LR7 ; ADD LR10 LR2 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.atiles }} ;;
    BEQ LR11 CR1 single ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.btiles }} ; DEC LR11 1 ;;
reduce:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.atiles }} ; BEQ LR11 CR1 final_product ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.btiles }} ; DEC LR11 1 ; B reduce ;;
final_product:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; B full_check ;;
single:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
full_check:
    BLT.S LR8 {{ cr.btiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row_advance ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.astep }} ; ADD LR2 LR2 LR15 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR13 ; SET LR5 CR0 ; B head ;;
row_advance:
    INC.MODP2 LR12 CR1 7 ;;
    BNE LR12 CR0 row ;;
    INC LR7 1 ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
