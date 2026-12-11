    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ; ADD LR7 LR1 LR5 ;;
chunk:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
    ADDB LRD8 LR4 ;;
gather:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR7 LR7 {{ cr.blocks }} ; INC LR6 1 ; INC LR13 1 ;;
    ADDBI LRD10 1 ; BEQ LR6 {{ cr.width }} last ;;
    BLT.S LR13 {{ cr.lanes }} gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ;;
    BNE LR4 {{ cr.lanes }} next_channel ;;
    SET LR4 CR0 ; INC LR5 1 ;;
next_channel:
    BLT.S LR3 {{ cr.channels }} channel ;;
    ADD LR1 LR1 {{ cr.batch_stride }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.batches }} batch ;;
    HALT ;;
