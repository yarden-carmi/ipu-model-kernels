    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR9 CR0 ; SET LR13 LR1 ;;
width:
    SET LR14 CR0 ; SET LR11 CR0 ; SET LR12 LR13 ;;
channel:
    SET LR3 LR12 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BEQ LR8 {{ cr.height }} final_store ;;
    BEQ LR6 {{ cr.replicated128 }} full_store ;;
advance:
    ADD LR3 LR3 {{ cr.row_step }} ; B pixel ;;
full_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    B advance ;;
final_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR14 1 ; INC LR11 1 ;;
    BGE.S LR14 {{ cr.channels_limit }} next_width ;;
    BLT.S LR11 {{ cr.lane_count }} channel ;;
    SET LR11 CR0 ; INC LR12 1 ; B channel ;;
next_width:
    INC LR9 1 ; ADD LR13 LR13 {{ cr.channel_chunks }} ;;
    BLT.S LR9 {{ cr.width_limit }} width ;;
    ADD LR1 LR1 {{ cr.batch_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ lr.batches_limit }} batch ;;
    HALT ;;
