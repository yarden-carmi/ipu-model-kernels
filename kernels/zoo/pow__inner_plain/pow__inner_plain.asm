    SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    SET LR2 CR0 ;;
row_loop:
    SET LR3 CR0 ;;
col_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VV LR1 R0 0 LR2 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ;;
    ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.cols }} last_col ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR3 {{ cr.cols }} col_loop ;;
last_col:
    ACTIVATE.QUANTIZE identity {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} row_loop ;;
    HALT ;;
