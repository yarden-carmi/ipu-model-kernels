    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR1 128 ;;
    SET LR8 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR9 CR0 ; SET LR10 LR14 ; SET LR15 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
column:
    SET LR12 CR0 ; SET LR13 LR10 ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 LR12 ;;
    INC LR11 128 ;;
    BLE.S LR11 {{ cr.rows }} limit_ready ;;
    SET LR11 {{ cr.rows }} ;;
limit_ready:
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR6 LR13 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR12 1 ;;
    ADDBI LRD4 1 ; BLT.S LR12 LR11 gather ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR13 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
    BLT.S LR12 {{ cr.rows }} group ;;
    INC LR9 1 ; INC LR15 1 ; ADDBI LRD2 1 ;;
    BGE.S LR9 {{ cr.cols }} next_batch ;;
    BLT.S LR15 LR1 column ;;
    SET LR15 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR10 1 ; B column ;;
next_batch:
    ADD LR14 LR14 {{ cr.batch_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.batches }} batch ;;
    HALT ;;
