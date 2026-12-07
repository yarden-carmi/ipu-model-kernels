    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; SET LR6 CR0 ;;
    INC LR2 128 ;;
plane:
    SET LR3 CR0 ; ADD LR4 LR6 LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_column }} CR0 tail ;;
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR1 1 ; SET LR7 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.channels }} ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate_column }} row ;;
tail:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR1 1 ; SET LR7 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.last_channel }} plane ;;
    SET LR5 CR0 ; ADD LR6 LR6 {{ cr.plane }} ; BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
