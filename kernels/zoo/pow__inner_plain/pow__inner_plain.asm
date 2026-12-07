    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    MULT.RC.VS LR2 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.inner }} full_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    SET LR1 CR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
full_row:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
