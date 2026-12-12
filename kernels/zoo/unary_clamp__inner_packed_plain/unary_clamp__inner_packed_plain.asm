    SET LR0 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.lower }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
row:
    MULT.RC.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR2 LR15 row ;;
    HALT ;;
