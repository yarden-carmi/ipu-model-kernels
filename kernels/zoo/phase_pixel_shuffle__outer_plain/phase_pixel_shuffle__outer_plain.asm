    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ;;
channel_loop:
    SET LR6 CR0 ; SET LR11 CR0 ;;
y_loop:
    SET LR7 LR5 ; SET LR8 CR0 ;;
phase_loop:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    ADDB LRD0 LR6 ; ADDB LRD2 LR11 ; SET LR9 CR0 ;;
pixel_loop:
    ADD LR10 LR7 LR9 ;;
    {% for b in range(s) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    {% if not loop.last %}ADD LR10 LR10 {{ cr.width }} ; ADDBI LRD2 1 ;;{% endif %}
    {% endfor %}
    ADDBI LRD2 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.width_limit }} pixel_loop ;;
    BNE LR11 CR0 store_row ;;
    SET LR11 {{ cr.out0_d3 }} ; BEQ CR0 CR0 next_phase ;;
store_row:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR11 CR0 ;;
next_phase:
    ADD LR7 LR7 {{ cr.phase_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.phase_limit }} phase_loop ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.height }} y_loop ;;
    BEQ LR11 CR0 next_channel ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
next_channel:
    ADD LR5 LR5 {{ cr.channel_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.total_channels }} channel_loop ;;
    HALT ;;
