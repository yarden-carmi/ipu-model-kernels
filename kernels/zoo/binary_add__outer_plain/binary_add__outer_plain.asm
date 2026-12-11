    SET LR5 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    MULT.EE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.scalar }}.L ; INC LR5 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR5 {{ cr.lane_limit }} loop ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.scalar }}.L ; INC LR5 1 ; INC LR1 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1 ;;
    BEQ LR1 {{ cr.limit }} end ;;
    SET LR5 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; B loop ;;
end:
    HALT ;;
