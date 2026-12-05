    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR12 CR0 ;;
row:
    SET LR3 CR0 ;;
chunk:
    ADD LR4 LR1 {{ cr.rhs }} ; SET LR5 LR3 ; SET LR6 CR0 ;;
    SET LR15 CR0 ; SET LR14 LR13 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
    ADD LR4 LR4 {{ cr.stride }} ; ADD LR5 LR5 {{ cr.stride }} ;;
    BEQ {{ cr.k }} CR1 single ;;
    MULT.RC.VE LR15 LR2 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; INC LR6 1 ;;
key:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC.MODP2 LR15 LR13 8 ; INC.MODP2 LR14 LR13 8 ; ADD LR5 LR5 {{ cr.stride }} ;;
    MULT.RC.VE LR15 LR2 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR4 LR4 {{ cr.stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.klast }} key ;;
    B finish ;;
single:
    MULT.RC.VE LR15 LR2 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
finish:
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} store_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B row_end ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B chunk ;;
row_end:
    INC LR2 1 ; INC LR7 1 ;;
    INC.MODP2 LR2 CR0 7 ;;
    BNE LR2 CR0 row_next ;;
    INC LR1 1 ;;
row_next:
    BLT.S LR7 {{ cr.n }} row ;;
    HALT ;;
