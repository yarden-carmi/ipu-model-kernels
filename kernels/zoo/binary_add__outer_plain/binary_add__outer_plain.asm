    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
    BEQ {{ cr.chunks }} CR1 fast_plane ;;
plane:
    SET LR3 CR0 ; SET LR6 CR0 ;;
column:
    SET LR7 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.chunks }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.width }} column ;;
    BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    B chunk ;;
fast_plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.width }} fast_end ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; B fast_row ;;
fast_end:
    BLT.S LR1 {{ cr.rows }} fast_plane ;;
    HALT ;;
