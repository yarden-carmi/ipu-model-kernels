    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.minus_one }} ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR4 CR0 ;;
element:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one }}.L ; ADD LR5 LR4 {{ cr.offset }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_lane }} element ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last_chunk }} chunk ;;
    HALT ;;
