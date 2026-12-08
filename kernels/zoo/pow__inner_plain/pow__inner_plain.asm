    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR4 ;;
loop:
    LD.MULT.CYCLIC LR1 CR2 LR0 ;;
    MULT.RC.VS LR0 0 LR0 CR5.L CR6.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR5.L CR7.L CR3 LR1 ;;
    BNE LR2 CR1 loop ; INC LR1 1 ; DEC LR2 1 ;;
    HALT ;;
