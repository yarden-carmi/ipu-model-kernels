    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    MULT.RC.VS LR2 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR1 1 ;;
    BNE LR1 {{ cr.chunks }} full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR1 CR0 ;;
    B next ;;
full_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
next:
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} row ;;
    HALT ;;
