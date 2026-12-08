    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR0 CR2 LR2 ;;
    MULT.RC.VS LR2 0 LR2 CR7.L CR4.L ; ACC.ADD.FIRST ;;
    INC LR1 1 ;;
    BLT.S LR1 CR9 full_row ;;
    ACTIVATE.QUANTIZE identity CR8.L CR5.L CR3 LR0 ;;
    SET LR1 CR0 ;;
    BEQ CR0 CR0 next_row ;;
full_row:
    ACTIVATE.QUANTIZE identity CR7.L CR5.L CR3 LR0 ;;
next_row:
    INC LR0 1 ;;
    BLT.S LR0 CR6 row_loop ;;
    HALT ;;
