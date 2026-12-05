    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    SET LR12 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
chunk:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR10 ;;
    INC LR8 1 ; LD.MULT R1 LR9 {{ cr.in1 }} ;;
    INC LR9 1 ;;
pixel:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; INC LR1 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; SET LR5 {{ cr.dest1 }} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; SET LR5 {{ cr.dest2 }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADDBI LRD2 1 ; INC LR11 1 ; SET LR5 CR0 ; BLT.S LR1 {{ cr.width }} pixel ;;
    SUB LR8 LR8 {{ cr.chunks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.chunks }} chunk ;;
    SET LR12 CR0 ; ADD LR8 LR8 {{ cr.chunks }} ; BLT.S LR9 {{ cr.total_chunks }} chunk ;;
    HALT ;;
