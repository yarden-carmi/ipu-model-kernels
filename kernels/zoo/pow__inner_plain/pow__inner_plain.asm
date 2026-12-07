    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
loop:
    LD.MULT.CYCLIC LR1 CR2 LR0 ;;
    MULT.RC.VS LR0 0 LR0 CR6.L CR4.L ; ACC.ADD.FIRST ;;
    INC LR2 1 ; BEQ LR2 CR7 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR6.L CR5.L CR3 LR1 ;;
    B next ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR6.H CR5.L CR3 LR1 ;;
    SET LR2 CR0 ;;
next:
    INC LR1 1 ;;
    BLT.S LR1 CR8 loop ;;
    HALT ;;
