{# Stream each RHS feature row and select its query feature. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR11 {{ cr.b }} ;;
batch:
    SET LR5 LR2 ; SET LR12 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR3 ;;
tile:
    SET LR8 LR5 ; SET LR9 LR7 ; SET LR10 {{ cr.k }} ;;
    SET LR4 LR13 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    SET LR15 CR1 ;;
    INC LR15 63 ;;
    BEQ {{ cr.k }} LR15 fast64 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
advance:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.limit128 }} inner ;;
    SET LR4 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
inner:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR10 1 ; BNE LR10 CR1 advance ;;
    B store ;;
fast64:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR10 2 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.ntiles }} ;;
fast64_loop:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.ntiles }} ; INC LR4 1 ; DEC LR10 1 ; BNE LR10 CR1 fast64_loop ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
store:
    DEC LR6 1 ; BNE LR6 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next_row ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR7 1 ;;
    INC LR1 1 ; B tile ;;
next_row:
    INC LR1 1 ; ADD LR13 LR13 {{ cr.k }} ; DEC LR12 1 ;;
normalize:
    BLT.S LR13 {{ cr.limit128 }} normalized ;;
    DEC LR13 128 ; INC LR2 1 ; INC LR5 1 ; B normalize ;;
normalized:
    BNE LR12 CR0 row ;;
    ADD LR3 LR3 {{ cr.bstep }} ; DEC LR11 1 ; BEQ LR11 CR1 done ;;
    B batch ;;
done:
    HALT ;;
