    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
batch_loop:
    SET LR7 CR0 ;;
group_loop:
    SET LR8 CR0 ; SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ;;
channel_loop:
    SET LR9 LR7 ; SET LR10 CR0 ;;
y_loop:
    {% for pair in range(s // 2) %}
    SUB LR11 LR9 {{ cr.row_step }} ; SET LR12 CR0 ; SET LR2 {{ cr.dst_lo }} ;;
    SET LR3 {{ cr.dst_hi }} ;;
    {% if pair %}ADDBI LRD0 {{ pair * 2 * s }} ;;{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.row_step }} ; INC LR12 1 ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
pixel_{{ pair }}:
    LD.MULT R0 LR11 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.row_step }} ; ADDBI LRD2 {{ s }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR12 1 ; BLT.S LR12 {{ cr.width }} pixel_{{ pair }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {% if pair %}ADDBI LRD0 {{ 256 - pair * 2 * s }} ;;{% endif %}
    {% endfor %}
    ADD LR9 LR11 {{ cr.row_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.height }} y_loop ;;
    ADDBI LRD0 {{ s * s }} ; INC LR8 1 ; BLT.S LR8 LR14 channel_loop ;;
    INC LR7 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.group_limit }} group_loop ;;
    HALT ;;
