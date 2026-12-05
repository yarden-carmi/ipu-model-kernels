    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ;;
output:
    LD.MULT R0 LR4 CR3 ;;
    INC LR4 1 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    LD.MULT.CYCLIC LR4 CR3 LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR14 CR15.L CR5.L ; ACC.ADD.FIRST ;;
    ADD LR7 LR0 LR6 ; SET LR8 CR0 ;;
channel:
    LD.MULT.CYCLIC LR7 CR2 LR15 ;;
    MULT.RC.VE LR5 LR8 0 LR14 CR15.L CR5.L ; ACC.ADD ; ADD LR7 LR7 CR10 ;;
    INC LR8 1 ;;
    BLT.S LR8 CR9 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; INC LR5 16 ;;
    BLT.S LR5 CR13 nextrow ;;
    SET LR5 CR0 ; INC LR6 1 ;;
nextrow:
    INC LR9 1 ;;
    BLT.S LR9 CR12 row ;;
    SET LR9 CR0 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 CR8 output ;;
    ADD LR0 LR0 CR11 ; INC LR2 1 ;;
    BLT.S LR2 CR7 batch ;;
    HALT ;;
