    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ;;
row:
    SET LR6 CR0 ;;
pixel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
block:
    LD.MULT.CYCLIC LR8 CR3 LR11 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR11 CR1 0 LR11 CR15.L CR5.L ; ACC.ADD.FIRST ;;
    ADD LR9 LR0 LR3 ; SET LR10 CR0 ;;
channel:
    LD.MULT R0 LR9 CR2 ;;
    ADD LR9 LR9 CR10 ;;
    LD.MULT.CYCLIC LR8 CR3 LR11 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR11 LR4 0 LR11 CR15.L CR5.L ; ACC.ADD ; INC LR10 1 ;;
    BLT.S LR10 CR9 channel ;;
    INC LR7 1 ;;
    BLT.S LR7 CR8 fullstore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR6.L CR4 LR1 ; B stored ;;
fullstore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L CR6.L CR4 LR1 ;;
stored:
    INC LR1 1 ;;
    BLT.S LR7 CR8 block ;;
    INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 CR13 pixel ;;
    INC LR5 1 ; INC LR13 1 ;;
    SET LR14 CR0 ;;
    INC LR14 8 ;;
    BLT.S LR13 LR14 nextrow ;;
    SET LR13 CR0 ; SET LR4 CR0 ; INC LR3 1 ;;
nextrow:
    BLT.S LR5 CR12 row ;;
    ADD LR0 LR0 CR11 ; INC LR2 1 ;;
    BLT.S LR2 CR7 batch ;;
    HALT ;;
