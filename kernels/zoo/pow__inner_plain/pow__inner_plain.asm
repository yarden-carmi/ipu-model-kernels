    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR0 CR2 LR2 ;;
    MULT.RC.VS LR2 0 LR2 CR6.L CR4.L ; ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BLT.S LR3 CR8 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR7.L CR5.L CR3 LR0 ;;
    BEQ CR0 CR0 next ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR6.L CR5.L CR3 LR0 ;;
next:
    INC LR0 1 ;;
    BLT.S LR3 CR8 chunk ;;
    INC LR1 1 ;;
    BLT.S LR1 CR9 row ;;
    HALT ;;
