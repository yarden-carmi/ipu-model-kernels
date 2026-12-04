# Scalar gather from the spatial lanes into the channel-packed output row.
# LR1 output row; LR2 source row; LR3 spatial lane; LR4 destination lane.
# LR5 channel; LR6 pixel count; LR7 batch; LR8 source y-row base.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR3 LR7 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
element:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_lane }}.L ; INC LR2 1 ; INC LR5 1 ;;
    INC LR4 1 ; BNE LR5 {{ cr.channels }} maybe_store ;;
    SET LR5 CR0 ; INC LR6 1 ; INC LR3 4 ;;
    BLT.S LR3 {{ cr.width }} same_y ;;
    SET LR3 LR7 ; ADD LR8 LR8 {{ cr.channels }} ;;
same_y:
    SET LR2 LR8 ;;
maybe_store:
    BEQ LR4 {{ cr.row_width }} full_row ;;
    BEQ LR6 {{ cr.pixels }} tail_row ;;
    B element ;;
full_row:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR4 CR0 ;;
    BNE LR6 {{ cr.pixels }} element ;;
    B next_batch ;;
tail_row:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
next_batch:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batch }} batch ;;
    HALT ;;
