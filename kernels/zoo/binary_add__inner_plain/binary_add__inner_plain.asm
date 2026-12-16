    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ;;
line:
    SET LR6 CR0 ;;
chunk:
    BGE.S LR6 {{ cr.ncm1 }} last_chunk ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.operand }} ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR6 1 ; INC LR2 1 ; INC LR3 1 ; BEQ CR0 CR0 chunk ;;
last_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.operand }} ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR2 2 ; INC LR3 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.lines_m1 }} line ;;
    HALT ;;
