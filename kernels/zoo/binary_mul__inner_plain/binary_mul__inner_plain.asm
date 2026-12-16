    SET LR0 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR11 ;;
    ADD LR9 LR9 CR9 ;;
plane:
    SET LR1 CR0 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR1 CR8 row ;;
    INC LR3 1 ;;
    BLT.S LR3 LR9 plane ;;
    HALT ;;
