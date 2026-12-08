    SET LR0 CR0 ; SET LR2 CR0 ; DEC LR5 1 ;;
row:
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR0 1 ; INC LR5 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR0 1 ; INC LR5 1 ; BLT.S LR0 {{ cr.lastrow }} row ;;
    HALT ;;
