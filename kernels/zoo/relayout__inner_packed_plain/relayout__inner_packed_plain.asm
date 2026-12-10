    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
height:
    SET LR13 CR0 ;;
width:
    SET LR3 LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if in0_d1 <= 128 %}
channel_short:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ cr.channels_limit }} channel_short ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% else %}
channel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    BLT.S LR9 {{ cr.full }} no_full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
no_full_store:
    BLT.S LR8 {{ cr.channels_limit }} channel ;;
    {% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ;; BLT.S LR13 {{ cr.width_limit }} width ;;
    INC LR10 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.src_pack }} group_continue ;;
    SET LR11 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR2 1 ;;
group_continue:
    BLT.S LR10 {{ cr.height }} height ;;
    {% if in0_d2 % ([in0_d2, 128 // in0_d3]|min) %}
    INC LR2 1 ;;
    {% endif %}
    ADD LR2 LR2 {{ cr.src_skip }} ; INC LR12 1 ;; BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;
