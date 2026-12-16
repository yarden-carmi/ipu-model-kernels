    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; INC LR0 1 ;;
row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR0 {{ cr.k7 }} 0 LR3 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds1 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
