    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BLT.S {{ cr.width }} {{ cr.threshold }} short ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ; BGE.S LR0 {{ cr.last }} last ;;
loop:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
last:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
short:
    DEC LR1 1 ; SET LR3 CR0 ;;
    DEC LR3 2 ;;
short_loop:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 2 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.partial }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.halfrows }} short_loop ;;
    HALT ;;
