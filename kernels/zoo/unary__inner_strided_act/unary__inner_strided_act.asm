    BNE LR13 CR0 packed_start ;;
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR13 CR0 ;;
block:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
column:
    SET LR9 CR0 ; SET LR12 LR11 ; SET LR7 CR0 ;;
chunk:
    SET LR1 LR12 ; SET LR3 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR1 LR1 {{ cr.in_stride }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
gather:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR1 LR1 {{ cr.in_stride }} ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.last_lane }} gather ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADDBI LRD6 1 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 LR15 next_chunk ;;
    ADDBI LRD4 1 ; INC LR8 1 ; BLT.S LR8 LR14 column ;;
    INC LR11 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.last_block }} block ;;
    ADD LR11 LR11 {{ cr.batch_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last_batch }} batch ;;
    HALT ;;
next_chunk:
    ADD LR12 LR12 {{ cr.chunk_stride }} ; SET LR7 CR0 ; B chunk ;;
packed_start:
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR15 CR1 ;;
{% for i in range(24) %}
    ADD LR15 LR15 LR15 ;;
{% endfor %}
packed_batch:
    SET LR13 CR0 ;;
packed_block:
    SET LR4 CR0 ; SET LR5 LR15 ; SET LR8 CR0 ;;
packed_pair:
    SET LR1 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR7 LR15 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.pack_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; ADD LR1 LR1 {{ cr.in_stride }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
packed_gather:
    MULT.RC.VE LR0 {{ cr.pack_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; ADDBI LRD6 2 ; ADD LR1 LR1 {{ cr.in_stride }} ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.last_lane }} packed_gather ;;
    MULT.RC.VE LR0 {{ cr.pack_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.pack_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADDBI LRD6 2 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.pack_down }} 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 16 on off LR0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    MULT.RC.VE LR0 {{ cr.pack_down }} 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 16 on_inv off LR0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADDBI LRD4 2 ; INC LR8 1 ; BLT.S LR8 LR12 packed_pair ;;
    INC LR11 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.last_block }} packed_block ;;
    ADD LR11 LR11 {{ cr.batch_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last_batch }} packed_batch ;;
    HALT ;;
