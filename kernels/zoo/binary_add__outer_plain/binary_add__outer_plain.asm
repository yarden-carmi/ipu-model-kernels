    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    BEQ {{ cr.chunks }} CR1 fast_column ;;
column:
    SET LR5 CR0 ;;
channel:
    SET LR6 LR3 ; SET LR7 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.operand }} ; INC LR7 1 ; SET LR8 LR1 ;;
    BEQ LR7 {{ cr.chunks }} last_chunk ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR6 1 ; BEQ CR0 CR0 chunk ;;
last_chunk:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.columns }} column ;;
    SET LR3 CR0 ; SET LR4 CR0 ; BLT.S LR1 {{ cr.rows }} column ;;
    HALT ;;
fast_column:
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR5 CR0 ;;
fast_channel:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.channels }} fast_channel ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.columns }} fast_column ;;
    SET LR3 CR0 ; SET LR4 CR0 ; BLT.S LR1 {{ cr.rows }} fast_column ;;
    HALT ;;
