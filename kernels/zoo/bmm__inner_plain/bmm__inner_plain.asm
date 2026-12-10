    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ;;
    BEQ LR9 CR0 store ;;
inner:
    INC LR7 1 ; INC LR8 64 ; BLT.S LR7 {{ cr.limit127 }} a_ready ;;
    SET LR7 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
a_ready:
    BLT.S LR8 {{ cr.limit128 }} b_ready ;;
    SET LR8 CR0 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
b_ready:
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 inner ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.achunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.brows }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.b }} batch ;;
    HALT ;;
