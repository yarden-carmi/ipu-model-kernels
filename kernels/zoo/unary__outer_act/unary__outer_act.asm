    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR14 CR0 ; SET LR11 CR0 ; SET LR12 LR1 ;;
channel:
    SET LR3 LR12 ; SET LR10 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d3 <= 128 %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR11 ;;
fast_height:
    SET LR8 CR0 ;;
fast_pixel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ; ADD LR3 LR3 LR9 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ cr.in0_d3 }} fast_pixel ;;
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.in0_d2 }} fast_height ;;
{% else %}
height:
    SET LR8 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; INC LR8 1 ; ADD LR3 LR3 LR9 ;;
    ADDBI LRD6 1 ; BEQ LR8 {{ cr.in0_d3 }} final_store ;;
    BNE LR6 LR13 pixel ;;
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ; B pixel ;;
final_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.in0_d2 }} height ;;
{% endif %}
    INC LR14 1 ; INC LR11 1 ;;
    BGE.S LR14 {{ cr.in0_d1 }} next_batch ;;
    BLT.S LR11 {{ cr.lane_count }} channel ;;
    SET LR11 CR0 ; INC LR12 1 ; B channel ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.in0_d0 }} batch ;;
    HALT ;;
