    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.width }} full_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR1 CR0 ;;
    B next ;;
full_row:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
next:
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} row ;;
    HALT ;;
