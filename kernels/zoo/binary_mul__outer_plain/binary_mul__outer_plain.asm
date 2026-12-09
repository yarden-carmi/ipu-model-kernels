    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BNE {{ cr.identity }} CR0 identity ;;
    DEC LR1 1 ; BEQ {{ cr.last_row }} CR0 scaled_single ;;
scaled_loop:
    MULT.VE LR2 {{ cr.fp_top }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 {{ cr.fp_base }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR1 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.penultimate }} scaled_loop ;;
    MULT.VE LR2 {{ cr.fp_top }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 {{ cr.fp_base }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; HALT ;;
scaled_single:
    MULT.VE LR2 {{ cr.fp_top }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR2 {{ cr.fp_base }} 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
identity:
    DEC LR1 1 ; BEQ {{ cr.last_row }} CR0 single ;;
loop:
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR1 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.penultimate }} loop ;;
last:
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; HALT ;;
single:
    INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
