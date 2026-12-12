    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
outer:
    SET LR1 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
loop:
    MULT.VE LR3 CR1 0 LR3 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.two }}.L ; ADD LR0 LR0 {{ cr.step }} ; INC LR1 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
    MULT.VE LR3 CR1 0 LR3 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.two }}.L ; ADD LR0 LR0 {{ cr.step }} ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR2 ; INC LR2 1 ; BLT.S LR2 {{ cr.rows }} outer ;;
    HALT ;;
