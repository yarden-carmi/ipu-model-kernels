    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
    BLT.S {{ cr.width }} LR2 packed ;;
plane:
    SET LR3 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} row ;;
    BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
packed:
    SET LR4 CR0 ; SET LR5 {{ cr.width }} ;;
    DEC LR4 1 ;;
packed_plane:
    SET LR3 CR0 ;;
packed_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR4 1 ; INC LR3 1 ; BEQ LR3 {{ cr.last_height }} packed_end ;;
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 ; INC LR1 1 ; BLT.S LR3 {{ cr.last_height }} packed_row ;;
    BLT.S LR4 {{ cr.last_output }} packed_plane ;;
    HALT ;;
packed_end:
    INC LR1 1 ; BLT.S LR4 {{ cr.last_output }} packed_plane ;;
    HALT ;;
