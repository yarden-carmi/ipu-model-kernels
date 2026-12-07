    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR1 CR2 LR0 ;;
    MULT.RC.VS LR0 0 LR0 CR6.L CR4.L ; ACC.ADD.FIRST ;;
    INC LR2 1 ;;
    BLT.S LR2 CR8 full_store ;;
    ACTIVATE.QUANTIZE identity CR7.L CR5.L CR3 LR1 ; SET LR2 CR0 ;;
    BEQ CR0 CR0 next_row ;;
full_store:
    ACTIVATE.QUANTIZE identity CR6.L CR5.L CR3 LR1 ;;
next_row:
    INC LR1 1 ;;
    BLT.S LR1 CR9 row_loop ;;
    HALT ;;
