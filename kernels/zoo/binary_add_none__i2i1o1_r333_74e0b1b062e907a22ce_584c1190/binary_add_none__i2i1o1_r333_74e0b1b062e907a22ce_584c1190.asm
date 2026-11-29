    INC LR6 128 ;;
column:
    SET LR4 CR0 ; SET LR5 LR1 ;;
row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR12 LR5 ; BGE.S LR5 {{ cr.last_input }} final_input ;;
    INC LR12 1 ;;
final_input:
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR6 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BEQ LR4 {{ cr.blocks }} last_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR5 1 ; BEQ LR0 CR0 row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.step_rows }} ; ADD LR2 LR2 {{ cr.step_lanes }} ;;
    BLT.S LR2 LR6 no_carry ;;
    INC LR1 1 ; SUB LR2 LR2 LR6 ;;
no_carry:
    INC LR11 1 ; BLT.S LR11 {{ cr.columns }} column ;;
    HALT ;;
