    SET LR4 CR0 ; SET LR0 CR0 ; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 {{ cr.slot1 }} ;;
    SET LR6 {{ cr.slot2 }} ; SET LR14 CR0 ; DEC LR3 1 ;;
batch:
    SET LR13 CR0 ; ADD LR1 LR0 {{ cr.chunks }} ;;
chunk:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR5 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR6 ;;
pixel:
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.RC.VV LR5 R0 0 LR4 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADDBI LRD10 1 ;;
    MULT.RC.VE LR6 CR1 0 LR4 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADDBI LRD10 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADDBI LRD8 1 ; INC LR3 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.last_pixel }} pixel ;;
    INC LR0 1 ; INC LR1 1 ; INC LR2 1 ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.chunks }} chunk ;;
    ADD LR0 LR0 {{ cr.chunks }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.in0_d0 }} batch ;;
    HALT ;;
