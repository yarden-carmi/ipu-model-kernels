    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR7 CR0 ;;
row:
    SET LR3 CR0 ;;
chunk:
    ADD LR4 LR1 {{ cr.rhs }} ; SET LR5 LR3 ; SET LR6 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR2 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.stride }} ; ADD LR5 LR5 {{ cr.stride }} ; INC LR6 1 ;;
    BGE.S LR6 {{ cr.k }} finish ;;
key:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR2 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.stride }} ; ADD LR5 LR5 {{ cr.stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.klast }} key ;;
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
