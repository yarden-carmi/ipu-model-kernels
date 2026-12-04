    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ;;
output_channel:
    SET LR5 CR0 ; LD.MULT.CYCLIC LR4 CR3 LR15 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 CR3 ;;
tile:
    SET LR6 LR4 ; ADD LR7 LR0 LR5 ; SET LR8 CR0 ;;
    MULT.RC.VE LR15 CR1 0 LR14 CR14.L CR5.L ; ACC.ADD.FIRST ;;
input_channel:
    LD.MULT.CYCLIC LR7 CR2 LR13 ;;
    MULT.RC.VE LR13 LR8 0 LR14 CR14.L CR5.L ; ACC.ADD ;;
    ADD LR7 LR7 CR7 ; INC LR8 1 ;;
    BLT.S LR8 CR8 input_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L CR6.L CR4 LR1 ;;
    INC LR1 1 ; INC LR5 1 ;;
    BLT.S LR5 CR7 tile ;;
    INC LR4 1 ; INC LR3 1 ;;
    BLT.S LR3 CR9 output_channel ;;
    ADD LR0 LR0 CR11 ; INC LR2 1 ;;
    BLT.S LR2 CR10 batch ;;
    HALT ;;
