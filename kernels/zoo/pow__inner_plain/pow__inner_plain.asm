    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    MULT.RC.VS LR2 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.cols }} full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    B next ;;
full_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
next:
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR3 {{ cr.cols }} inner ;;
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
