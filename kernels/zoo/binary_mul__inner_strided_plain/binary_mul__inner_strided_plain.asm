    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 LR12 ;;
head:
    SET LR9 CR0 ; SET LR8 LR15 ;;
channel:
    SET LR2 LR8 ; SET LR3 LR14 ; SET LR4 CR0 ;;
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% for i in range(24) %}
    ADD LR5 LR5 LR5 ;;
    {% endfor %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    SET LR10 CR0 ;;
element:
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR10 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.lanes }} same_row ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
same_row:
    BLT.S LR10 {{ cr.head_stride }} element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR8 LR8 {{ cr.chunks }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    ADD LR14 LR14 {{ cr.head_stride }} ; INC LR13 1 ;;
    BLT.S LR14 {{ cr.lanes }} head_nowrap ;;
    SUB LR14 LR14 {{ cr.lanes }} ; INC LR15 1 ;;
head_nowrap:
    BLT.S LR13 {{ cr.heads }} head ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
