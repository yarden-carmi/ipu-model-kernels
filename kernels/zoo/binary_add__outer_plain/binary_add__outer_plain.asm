    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT R1 LR5 {{ cr.operand }} ; SET LR3 CR0 ;;
    INC LR5 1 ; INC LR3 128 ;;
column:
    SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ {{ cr.per_column_minus_one }} CR0 last_row ;;
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.per_column_minus_one }} row ;;
last_row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.limit_lane }} column ;;
    BLT.S LR1 {{ cr.rows }} block ;;
    HALT ;;
