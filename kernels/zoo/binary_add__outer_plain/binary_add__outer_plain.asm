    DEC LR5 1 ; MULT.VE LR0 CR0 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR3 128 ;;
    SET LR2 {{ cr.rows }} ; DEC LR1 1 ; DEC LR0 1 ;;
loop:
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 {{ cr.half }} 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR2 1 ; BNE LR2 CR1 loop ;;
    HALT ;;
