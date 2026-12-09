    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
channel:
    SET LR8 CR0 ; SET LR9 LR6 ;;
batch:
    SET LR3 CR0 ; SET LR4 LR9 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ {{ cr.plane_last }} CR0 final ;;
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR10 LR5 ; INC LR5 1 ; INC LR4 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.plane_penultimate }} row ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR10 LR5 ; INC LR5 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_last }} batch ;;
    ADD LR6 LR6 {{ cr.plane }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channel_last }} channel ;;
    HALT ;;
