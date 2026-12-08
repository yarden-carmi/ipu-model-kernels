    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SET LR3 {{ cr.batch_128 }}.H ; SET LR12 CR0 ;;
batch_loop:
    SET LR11 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
width_loop:
    SET LR10 CR0 ; SET LR13 LR14 ;;
channel_loop:
    SET LR9 CR0 ; ADD LR1 LR13 LR15 ;;
height_chunk:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 7 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR8 1 ;;
{% if in0_d2 % 128 %}
    SET LR5 {{ cr.chunk_tail }}.L ; ADDBI LRD6 1 ;; DEC LR5 1 ;; BEQ LR9 LR5 partial_check ;;
    BLT.S LR8 {{ cr.batch_128 }}.H gather ;;
{% else %}
    ADDBI LRD6 1 ; BLT.S LR8 {{ cr.batch_128 }}.H gather ;;
{% endif %}
    BEQ CR0 CR0 gathered ;;
{% if in0_d2 % 128 %}
partial_check:
    BLT.S LR8 {{ cr.chunk_tail }}.H gather ;;
{% endif %}
gathered:
    LD.MULT R1 LR2 {{ cr.operand }} ;;
{% if in0_d2 % 128 %}
    BEQ LR9 LR5 partial_store ;;
{% endif %}
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 stored ;;
{% if in0_d2 % 128 %}
partial_store:
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endif %}
stored:
    INC LR9 1 ;; BLT.S LR9 {{ cr.chunk_tail }}.L height_chunk ;;
    ADD LR13 LR13 {{ cr.plane }} ; INC LR10 1 ;; BLT.S LR10 {{ cr.width_channels }}.H channel_loop ;;
    INC LR11 1 ; INC LR4 1 ;; BLT.S LR4 {{ cr.width_channels }}.L width_more ;; BEQ CR0 CR0 width_done ;;
width_more:
    BLT.S LR11 {{ cr.batch_128 }}.H width_loop ;;
    SET LR11 CR0 ; INC LR15 1 ; BEQ CR0 CR0 width_loop ;;
width_done:
    ADD LR14 LR14 {{ cr.batch }} ; INC LR12 1 ;; BLT.S LR12 {{ cr.batch_128 }}.L batch_loop ;;
    HALT ;;
