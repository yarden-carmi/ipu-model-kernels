    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR11 CR0 ;;
    INC LR11 8 ;;
batch:
    SET LR3 CR0 ;;
tile:
    SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
pixel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
block:
    LD.MULT.CYCLIC LR7 CR3 LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR14 CR15.L CR5.L ; ACC.ADD.FIRST ; INC LR7 1 ;
    ADD LR9 LR0 LR3 ; SET LR10 CR0 ;;
channel:
    LD.MULT R0 LR9 CR2 ;;
    LD.MULT.CYCLIC LR7 CR3 LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR14 CR15.L CR5.L ; ACC.ADD ;
    ADD LR9 LR9 CR10 ; INC LR7 1 ; INC LR10 1 ;;
    BLT.S LR10 CR9 channel ;;
    INC LR8 1 ;;
    BGE.S LR8 CR8 last_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR6 CR12 pixel ;;
    ADD LR5 LR5 CR13 ; INC LR4 1 ;;
    BLT.S LR4 LR11 row ;;
    INC LR3 1 ;;
    BLT.S LR3 CR10 tile ;;
    ADD LR0 LR0 CR11 ; INC LR2 1 ;;
    BLT.S LR2 CR7 batch ;;
    HALT ;;
