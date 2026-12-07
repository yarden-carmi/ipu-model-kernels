    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    LD.MULT.CYCLIC LR0 CR2 LR2 ;;
    MULT.RC.VS LR2 0 LR2 CR6.L CR4.L ; ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BLT.S LR3 CR8 notlast ;;
    ACTIVATE.QUANTIZE identity CR7.L CR5.L CR3 LR0 ;;
    BEQ LR2 CR0 next ;;
notlast:
    ACTIVATE.QUANTIZE identity CR6.L CR5.L CR3 LR0 ;;
next:
    INC LR0 1 ;;
    BLT.S LR3 CR8 inner ;;
    INC LR1 1 ;;
    BLT.S LR0 CR9 outer ;;
    HALT ;;
