    INC LR2 128 ; BEQ {{ cr.remainder }} CR0 loop ;;
    SET LR5 {{ cr.blocks }} ;;
    DEC LR5 1 ;;
partial_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR5 CR0 partial_last ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; DEC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BGE.S CR0 CR0 partial_loop ;;
partial_last:
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.last_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.last_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; SET LR5 {{ cr.blocks }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; DEC LR5 1 ; BLT.S LR4 {{ cr.rows }} partial_loop ;;
    HALT ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.rows }} loop ;;
    HALT ;;
