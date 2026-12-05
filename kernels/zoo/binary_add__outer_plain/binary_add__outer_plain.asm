    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    MULT.VE LR1 CR0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.scalar }} ;;
    SET LR3 CR0 ; SET LR0 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    INC LR3 128 ;;
    BNE {{ cr.tail }} {{ cr.full }} loop ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; BGE.S LR0 {{ cr.limit }} fast_last ;;
fast_loop:
    MULT.EE LR3 {{ cr.half }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR0 {{ cr.limit }} fast_loop ;;
fast_last:
    MULT.EE LR3 {{ cr.half }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; HALT ;;
loop:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.half }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR0 1 ; INC LR4 1 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR0 1 ; INC LR4 1 ; SET LR2 CR0 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
