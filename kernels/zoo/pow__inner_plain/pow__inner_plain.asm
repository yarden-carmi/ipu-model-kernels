    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ; INC LR3 1 ;;
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d0 }} row ;;
    HALT ;;
