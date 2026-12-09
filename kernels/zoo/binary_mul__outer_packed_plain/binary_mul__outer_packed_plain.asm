    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 single ;;
    DEC LR1 1 ;;
loop:
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR1 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.penultimate }} loop ;;
last:
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; HALT ;;
single:
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
