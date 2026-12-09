    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
outer:
    SET LR4 CR0 ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.blocks }} tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR4 {{ cr.blocks }} inner ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.in0_d0 }} outer ;;
    HALT ;;
