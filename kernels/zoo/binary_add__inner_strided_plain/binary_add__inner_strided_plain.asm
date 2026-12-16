    SET LR1 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ; ADD LR9 LR9 {{ cr.step }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR2 {{ cr.lim }} loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.wrap }} ; SET LR2 CR0 ; INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR8 {{ cr.blocks }} loop ;;
    HALT ;;
