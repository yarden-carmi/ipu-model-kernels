    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 127 ;;
pixel:
    LD.MULT.CYCLIC LR0 CR2 LR2 ; SET LR3 CR0 ; SET LR4 CR0 ;;
block:
    LD.MULT R0 LR3 CR4 ; SET LR5 CR0 ;;
    MULT.VE LR2 CR1 0 LR2 CR15.L CR7.L ; ACC.ADD.FIRST ; DEC LR5 1 ;;
dot:
    LD.MULT R0 LR4 CR3 ;;
    MULT.RC.VV LR2 R0 0 LR2 CR15.L CR6.L ; AGG.SUM LR5 CR15.L ; INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR4 CR10 dot_endcheck ;;
    B finish_block ;;
dot_endcheck:
    BLT.S LR5 LR6 dot ;;
finish_block:
    INC LR3 1 ;;
    BEQ LR3 CR9 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L CR8.L CR5 LR1 ;;
    INC LR1 1 ; B block ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR8.L CR5 LR1 ; INC LR0 1 ;;
    INC LR1 1 ; BLT.S LR0 CR11 pixel ;;
    HALT ;;
