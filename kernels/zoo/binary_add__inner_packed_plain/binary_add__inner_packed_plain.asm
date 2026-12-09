    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR1 LR5 ; SET LR7 CR0 ;;
channel:
    SET LR8 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.plane_end }} CR0 final ;;
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR9 {{ cr.operand }} ; ADD LR10 LR9 CR0 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR8 1 ; INC LR9 1 ; BLT.S LR8 {{ cr.penultimate }} row ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR9 {{ cr.operand }} ; ADD LR10 LR9 CR0 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR9 1 ;;
    ADD LR1 LR1 {{ cr.input_skip }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channels }} channel ;;
    ADD LR5 LR5 {{ cr.plane }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
