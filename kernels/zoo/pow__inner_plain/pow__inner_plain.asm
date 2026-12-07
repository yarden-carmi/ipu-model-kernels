    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    BEQ LR2 {{ cr.blocks }} tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
tail:
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
