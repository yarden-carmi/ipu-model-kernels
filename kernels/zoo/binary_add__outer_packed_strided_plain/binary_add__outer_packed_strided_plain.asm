// The view walks storage offsets consecutively in (channel, height, batch)
// order. Decode that stream in the stored tensor's canonical index order,
// then step in0's packed physical rows without materializing the view.
    INC LR13 128 ;;
plane:
    SET LR11 CR0 ;;
row:
    LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 CR0 ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
lane:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; INC LR11 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.H ; ADD LR1 LR1 {{ cr.stride }} ; BNE LR3 {{ cr.channels }} advance ;;
    SET LR3 CR0 ; INC LR6 1 ; INC LR10 1 ;;
    BEQ LR6 {{ cr.height }} next_batch ;;
    DEC LR10 64 ;;
    BLT.S LR10 CR0 same_group ;;
    SET LR10 CR0 ; ADD LR9 LR9 {{ cr.group }} ;;
    SET LR8 LR9 ; SET LR2 LR7 ; B update_row ;;
same_group:
    INC LR10 64 ; ADD LR2 LR2 {{ cr.width }} ;;
normalize:
    DEC LR2 128 ;;
    BLT.S LR2 CR0 lane_ready ;;
    INC LR8 1 ; B normalize ;;
lane_ready:
    INC LR2 128 ; B update_row ;;
next_batch:
    SET LR6 CR0 ; SET LR10 CR0 ; INC LR7 1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR2 LR7 ; B normalize ;;
update_row:
    SET LR1 LR8 ;;
advance:
    INC LR5 1 ; BEQ LR11 {{ cr.plane }} last_row ;;
    DEC LR5 128 ;;
    BLT.S LR5 CR0 more_lanes ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B row ;;
more_lanes:
    INC LR5 128 ; B lane ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.channels }} plane ;;
    HALT ;;
