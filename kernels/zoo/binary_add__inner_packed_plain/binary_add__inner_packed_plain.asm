    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 {{ cr.in0_d3 }} ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; SET LR6 CR0 ;;
    LD.MULT R1 LR6 {{ cr.operand }} ;;
loop:
    MULT.RC.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ;;
    MULT.VE LR2 CR1 0 LR4 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R1 LR6 {{ cr.operand }} ; INC LR6 1 ; INC LR1 1 ;;
    MULT.RC.VE LR3 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1 ; SET LR5 LR1 ;;
    MULT.VE LR2 CR1 0 LR4 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R1 LR6 {{ cr.operand }} ; INC LR6 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.rows_last }} loop ;;
    HALT ;;
