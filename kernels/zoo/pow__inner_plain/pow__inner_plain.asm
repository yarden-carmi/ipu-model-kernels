    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.row_width }} full_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SET LR2 CR0 ;;
    BEQ CR0 CR0 next_row ;;
full_row:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next_row:
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row_loop ;;
    HALT ;;
