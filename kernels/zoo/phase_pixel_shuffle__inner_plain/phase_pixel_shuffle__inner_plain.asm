    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ;;
channel_loop:
    SET LR6 CR0 ; SET LR10 LR9 ;;
batch_loop:
    SET LR7 CR0 ; SET LR11 LR10 ;;
y_loop:
    SET LR12 LR11 ; SET LR13 CR0 ;;
phase_loop:
    {% for b in range(s) %}
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; SET LR2 {{ cr.dst_lo }} ;;
    SET LR3 {{ cr.dst_hi }} ;;
    {% if b %}ADDBI LRD2 {{ b }} ;;{% endif %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    ADD LR12 LR12 {{ cr.stride }} ;;
    {% for x in range((in0_d3 + 7) // 8) %}
    {% if x %}ADDBI LRD0 8 ; ADDBI LRD2 {{ 8 * s }} ;;{% endif %}
    MULT.VE LR15 CR1 0 LR15 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR13 1 ; BLT.S LR13 LR8 phase_loop ;;
    INC LR11 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.y_limit }} y_loop ;;
    ADD LR10 LR10 LR14 ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_limit }} batch_loop ;;
    ADD LR9 LR9 {{ cr.channel_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.channel_limit }} channel_loop ;;
    HALT ;;
