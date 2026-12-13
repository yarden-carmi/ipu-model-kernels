    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
plane:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; SET LR5 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR7 1 ; SUB LR9 LR9 {{ cr.byte_step }} ; SET LR10 CR0 ;;
lane:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD8 7 ; INC LR7 2 ; ADD LR9 LR9 {{ cr.byte_step }} ; INC LR10 1 ; BLT.S LR10 LR12 lane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR15 row ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR14 plane ;;
    HALT ;;
