    SET LR0 CR0 ;;
    SET LR1 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    MULT.RC.VS LR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} row_loop ;;
    HALT ;;
