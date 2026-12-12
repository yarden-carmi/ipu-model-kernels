    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
plane:
    SET LR1 LR8 ; SET LR2 LR9 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ;;
row:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.valid_rows }} row ;;
    SET LR3 CR0 ;;
pad:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.padding }} pad ;;
    ADD LR8 LR8 {{ cr.in_stride }} ; ADD LR9 LR9 {{ cr.out_stride }} ; INC LR10 1 ; BLT.S LR10 {{ cr.planes }} plane ;;
    HALT ;;
