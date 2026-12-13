    SET LR0 CR0 ; SET LR1 {{ cr.start }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; DEC LR1 1 ;;
    DEC LR2 1 ; SET LR9 {{ cr.lo }} ; SET LR10 {{ cr.hi }} ;;
    SET LR11 CR1 ; SET LR12 {{ cr.row_step }} ;;
    BEQ LR12 LR10 narrow ;;
    SET LR12 CR1 ;;
    INC LR12 1 ;;
wide:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR10 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR12 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} wide ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR3 1 ; SET LR8 CR0 ; BLT.S LR3 {{ cr.pixels }} wide ;;
    HALT ;;
narrow:
    ADD LR12 LR9 LR10 ;;
    SET LR13 CR1 ; SET LR14 CR1 ;;
    INC LR13 1 ; INC LR14 2 ;;
pixel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on LR11 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    MULT.RC.VE LR12 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on LR11 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} pixel ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR3 1 ; SET LR8 CR0 ; BLT.S LR3 {{ cr.pixels }} pixel ;;
    HALT ;;
