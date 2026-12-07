    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR3 LR0 CR1 ; BEQ {{ cr.blocks }} CR1 single ;;
row:
    SET LR4 CR0 ;;
block:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    BEQ LR4 {{ cr.blocks }} last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; B block ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.last }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.rows_end }} row ;;
    HALT ;;
single:
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ LR1 {{ cr.rows_end }} single_last ;;
single_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.last }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.loop_end }} single_loop ;;
single_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.last }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
