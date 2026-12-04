    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
pixel:
    LD.MULT R0 LR0 CR2 ; SET LR3 CR0 ; SET LR4 CR0 ;;
block:
    LD.MULT.CYCLIC LR3 CR3 LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 CR15.L CR5.L ; ACC.ADD.FIRST ; INC LR3 1 ; SET LR5 CR0 ;;
channel:
    LD.MULT.CYCLIC LR3 CR3 LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 CR15.L CR5.L ; ACC.ADD ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 CR9 channel ;;
    INC LR4 1 ;;
    BGE.S LR4 CR8 last_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; INC LR0 1 ;;
    BLT.S LR0 CR7 pixel ;;
    HALT ;;
