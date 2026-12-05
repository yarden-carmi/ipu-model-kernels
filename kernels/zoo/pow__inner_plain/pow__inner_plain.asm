    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR1 CR2 LR2 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    NOP ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L CR3 LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last }} row_loop ;;
    HALT ;;
