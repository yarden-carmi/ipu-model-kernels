    SET LR0 CR0 ; DEC LR1 1 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR12 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR15 LR14 ; SET LR9 CR0 ;;
{% for chunk in range((out0_d2 + 127) // 128) %}
    SET LR2 LR15 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
element_{{ chunk }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR8 1 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR8 {{ cr.last_elements if loop.last else cr.elements }} element_{{ chunk }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR15 LR15 {{ cr.tile_stride }} ;;
{% endfor %}
    ADDBI LRD4 1 ; INC LR10 1 ; INC LR13 1 ; BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    BLT.S LR13 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
