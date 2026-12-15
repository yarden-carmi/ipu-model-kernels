    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ;;
height_loop:
    SET LR9 CR0 ; SET LR12 LR4 ; SET LR13 LR5 ;;
channel_loop:
    SET LR1 LR12 ; SET LR2 LR13 ; SET LR7 CR0 ;;
    SET LR3 CR0 ;;
element_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.H ;;
    INC LR3 1 ; INC LR7 1 ; ADD LR1 LR1 {{ cr.hrow }} ;;
    ADD LR2 LR2 {{ cr.hlane }} ;;
    BLT.S LR2 {{ cr.lanes }} no_lane_carry ;;
    DEC LR2 128 ; INC LR1 1 ;;
no_lane_carry:
    BEQ LR7 {{ cr.wout }} end_row ;;
    BLT.S LR3 {{ cr.lanes }} element_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR3 CR0 ;;
    INC LR6 1 ; BEQ CR0 CR0 element_loop ;;
end_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; ADD LR12 LR12 {{ cr.crow }} ; ADD LR13 LR13 {{ cr.clane }} ;;
    INC LR9 1 ;;
    BLT.S LR13 {{ cr.lanes }} no_channel_carry ;;
    DEC LR13 128 ; INC LR12 1 ;;
no_channel_carry:
    BLT.S LR9 {{ cr.channels }} channel_loop ;;
    INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR5 {{ cr.lanes }} no_height_carry ;;
    SET LR5 CR0 ; INC LR4 1 ;;
no_height_carry:
    BLT.S LR8 {{ cr.hout }} height_loop ;;
    HALT ;;
