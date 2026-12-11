    SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; INC LR5 127 ;;
lane:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one_lane }}.L ; INC LR5 1 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ cr.one_lane }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one_lane }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.lane_limit }} lane ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
