    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BEQ CR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} row ;;
    HALT ;;
