    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer_loop:
    SET LR3 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.rows_per }} last_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR3 {{ cr.rows_per }} row_loop ;;
last_row:
    ACTIVATE.QUANTIZE identity {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.outer }} outer_loop ;;
    HALT ;;
