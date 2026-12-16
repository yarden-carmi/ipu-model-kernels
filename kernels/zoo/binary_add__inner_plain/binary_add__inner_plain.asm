    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 128 ;;
channel_loop:
    SET LR6 CR0 ; SET LR7 LR5 ;;
batch_loop:
    SET LR8 CR0 ; SET LR9 LR7 ;;
row_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR1 1 ; INC LR9 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.last_plane }} row_loop ;;
    ADD LR7 LR7 {{ cr.batch_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.last_batch }} batch_loop ;;
    ADD LR5 LR5 {{ cr.plane }} ; INC LR4 1 ; BLT.S LR4 {{ cr.last_channel }} channel_loop ;;
    HALT ;;
