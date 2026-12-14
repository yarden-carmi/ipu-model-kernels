    SET LR0 CR0 ; SET LR1 CR0 ;;
loop:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR2 1 ;;
    BEQ LR2 {{ cr.per_row }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    BEQ CR0 CR0 next ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    SET LR2 CR0 ;;
next:
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
