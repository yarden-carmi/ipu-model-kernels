    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR14 CR0 ;;
head:
    SET LR7 CR0 ;;
position:
    ADD LR9 LR6 LR7 ; SET LR8 CR0 ;;
chunk_index:
    BLT.S LR9 {{ cr.width }} chunk_ready ;;
    SUB LR9 LR9 {{ cr.width }} ; INC LR8 1 ; B chunk_index ;;
chunk_ready:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    ADDB LRD0 LR9 ; ADD LR11 LR5 LR8 ;;
output_chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
channel:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR4 ;;
    MULT.RC.VE LR4 {{ cr.scalar }} 0 LR4 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR15 1 ;;
    ADDBI LRD2 1 ; ADD LR11 LR11 {{ cr.chunks_in }} ; INC LR10 1 ;;
    BGE.S LR10 {{ cr.channels }} last_chunk ;;
    BLT.S LR15 {{ cr.width }} channel ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; B output_chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.positions }} position ;;
    ADD LR6 LR6 {{ cr.positions }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.heads }} head ;;
    SET LR10 CR0 ;;
advance_batch:
    ADD LR5 LR5 {{ cr.chunks_in }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.channels }} advance_batch ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
