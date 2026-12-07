    LD.MULT R0 LR0 {{ cr.const0 }} ; SET LR1 {{ cr.start }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.end }} next ;;
    HALT ;;
next:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B loop ;;
