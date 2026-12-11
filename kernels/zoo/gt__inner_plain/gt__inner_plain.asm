    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.threshold_hi }} ;;
    MULT.VE LR0 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.threshold_lo }} ;;
    MULT.VE LR0 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.norm }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.norm }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.fallback }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_fallback }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.row_limit }} row ;;
    HALT ;;
