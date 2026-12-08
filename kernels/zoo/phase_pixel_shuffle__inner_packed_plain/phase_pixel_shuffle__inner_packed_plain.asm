    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ;;
channel_loop:
    SET LR6 CR0 ; SET LR7 LR5 ; SET LR9 CR0 ;;
y_loop:
    SET LR10 LR7 ; SET LR8 CR0 ;;
phase_loop:
    {% for b in range(s) %}
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; SET LR2 {{ cr.dst_lo }} ;;
    SET LR3 {{ cr.dst_hi }} ;;
    ADDB LRD0 LR9 ; {% if b %}ADDBI LRD2 {{ b }} ;{% endif %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    ADD LR10 LR10 {{ cr.stride }} ;;
    {% for x in range((in0_d3 + 7) // 8) %}
    {% if x %}ADDBI LRD0 8 ; ADDBI LRD2 {{ 8 * s }} ;;{% endif %}
    MULT.VE LR15 CR1 0 LR15 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.phase_limit }} phase_loop ;;
    ADD LR9 LR9 LR14 ; INC LR6 1 ;;
    BLT.S LR9 LR13 no_group_step ;;
    SET LR9 CR0 ; INC LR7 1 ;;
no_group_step:
    BLT.S LR6 {{ cr.height }} y_loop ;;
    ADD LR5 LR5 {{ cr.channel_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.total_channels }} channel_loop ;;
    HALT ;;
