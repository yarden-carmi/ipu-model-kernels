    SET LR1 CR0 ; SET LR3 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR4 CR0 ; SET LR5 {{ cr.last_lane }} ;;
element:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one }}.L ; INC LR5 1 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_lane }} element ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} row ;;
    HALT ;;
