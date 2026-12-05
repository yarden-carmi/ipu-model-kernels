    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ; BGE.S LR2 {{ cr.last }} last ;;
loop:
    MULT.RC.VE LR0 {{ cr.scale_hi }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.scale_lo }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
last:
    MULT.RC.VE LR0 {{ cr.scale_hi }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.scale_lo }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
