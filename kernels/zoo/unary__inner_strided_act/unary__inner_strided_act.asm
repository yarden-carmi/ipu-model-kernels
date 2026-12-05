    SET LR2 {{ cr.minus_one }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR13 CR0 ;;
block:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
column:
    SET LR9 CR0 ; SET LR12 LR11 ;;
chunk:
    SET LR1 LR12 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR1 LR1 {{ cr.in_stride }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
gather:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR1 LR1 {{ cr.in_stride }} ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.last_lane }} gather ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR9 1 ; ADD LR12 LR12 {{ cr.chunk_stride }} ; BLT.S LR9 {{ cr.last_chunk }} chunk ;;
    ADDBI LRD4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.last_column }} column ;;
    INC LR11 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.last_block }} block ;;
    ADD LR11 LR11 {{ cr.batch_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last_batch }} batch ;;
    HALT ;;
