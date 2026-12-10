    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR13 CR0 ; SET LR15 LR12 ;;
head:
    SET LR9 CR0 ; SET LR8 LR15 ; SET LR14 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR2 LR8 ; SET LR4 CR0 ; SET LR5 LR14 ;;
    {% for i in range(24) %}
    ADD LR5 LR5 LR5 ;;
    {% endfor %}
    SET LR3 CR0 ;;
element:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR3 1 ; INC LR10 1 ;;
    ADDBI LRD6 1 ; BLT.S LR10 {{ cr.lanes }} no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR1 1 ;;
    SET LR10 CR0 ;;
no_store:
    BLT.S LR3 {{ cr.head_stride }} element ;;
    INC LR14 1 ; INC LR9 1 ;;
    BEQ LR9 {{ cr.channels }} group_end ;;
    BLT.S LR14 {{ cr.lanes }} no_wrap ;;
    SET LR14 CR0 ; INC LR8 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.channels }} more_channel ;;
    B group_end ;;
more_channel:
    SET LR3 CR0 ;;
    INC.MODP2 LR3 LR9 2 ;;
    BNE LR3 CR0 channel ;;
group_end:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR9 {{ cr.channels }} group ;;
    SUB LR2 LR2 LR8 ;;
    ADD LR15 LR15 LR2 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.heads }} head ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
