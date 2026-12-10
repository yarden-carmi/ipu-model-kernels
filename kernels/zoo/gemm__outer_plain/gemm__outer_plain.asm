{# Compute a contiguous output row from one input lane, using weight rows
   arranged by output segment and reduction index. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR1 1 ;;
row:
    SET LR7 LR3 ; SET LR8 LR4 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
reduce:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; ADD LR7 LR7 {{ cr.pitch }} ; INC LR9 1 ; BLT.S LR9 {{ cr.k_last }} reduce ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR4 LR8 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR5 {{ cr.group_last }} next ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR2 1 ; BLT.S LR2 {{ cr.lane_last }} next ;;
    SET LR2 CR0 ; ADD LR3 LR3 {{ cr.in0_d2 }} ;;
next:
    BLT.S LR6 {{ cr.rows }} row ;;
    HALT ;;
