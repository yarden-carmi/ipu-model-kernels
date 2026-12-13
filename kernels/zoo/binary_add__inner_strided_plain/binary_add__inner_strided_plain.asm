    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 {{ cr.lane_offset }} ;;
channel:
    SET LR6 CR0 ;;
column:
    SET LR1 LR3 ; SET LR2 LR4 ; SUB LR7 LR0 CR1 ;;
height:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ; MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR1 2 ; INC LR2 1 ; BLT.S LR7 {{ cr.height_last }} height ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR9 LR5 {{ cr.width }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR5 1 ; INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.width_last }} column ;;
    INC LR3 1 ; ADD LR4 LR4 {{ cr.height }} ; ADD LR5 LR5 {{ cr.width }} ;;
    SET LR8 {{ cr.lane_offset }} ; BLT.S LR3 {{ cr.channel_last }} channel ;;
    HALT ;;
