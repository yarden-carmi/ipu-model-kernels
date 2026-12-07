    SET LR5 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR14 LR15 ;;
chunk:
    SET LR3 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 LR14 ;;
tile:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR1 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD10 LRD8 7 ; ADD LR6 LR6 {{ cr.chunks }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
col:
    MULT.EE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD10 LRD8 7 ; ADD LR6 LR6 {{ cr.chunks }} ; ADDBI LRD8 1 ; INC LR13 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR13 {{ cr.penultimate }} col ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD10 LRD8 7 ; ADDBI LRD8 1 ; ADD LR6 LR6 {{ cr.chunks }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR4 1 ;;
    INC LR5 1 ; BLT.S LR4 {{ cr.tiles }} tile ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.count128 }} row ;;
    INC LR14 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.chunks }} chunk ;;
    ADD LR15 LR15 {{ cr.batchstride }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.batches }} batch ;;
    HALT ;;
