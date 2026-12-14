    SET LR1 CR0 ; SET LR2 CR0 ;;
tile:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR3 LR1 ;;
    SET LR10 CR0 ;;
    INC LR10 127 ;;
    INC LR10 1 ; BNE LR1 {{ cr.mtm1 }} nloop ;;
    SET LR10 {{ cr.lastcnt }} ;;
nloop:
    SET LR6 CR0 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; ADD LR7 LR2 LR6 ;;
    SET LR8 CR0 ; SET LR9 LR10 ; INC LR5 1 ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
lane0:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.L ; INC LR8 1 ; ADD LR7 LR7 {{ cr.chunks }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR9 1 ; BNE LR9 CR1 lane0 ;;
    SET LR6 CR1 ;;
    BLT.S LR6 {{ cr.chunks }} chunk ;;
    B store ;;
chunk:
    LD.MULT R0 LR5 {{ cr.w }} ; ADD LR7 LR2 LR6 ;;
    SET LR8 CR0 ; SET LR9 LR10 ; INC LR5 1 ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
lanec:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR8 1 ; ADD LR7 LR7 {{ cr.chunks }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR9 1 ; BNE LR9 CR1 lanec ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.chunksm1 }} chunk ;;
store:
    BEQ LR1 {{ cr.mtm1 }} store_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B store_done ;;
store_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
store_done:
    ADD LR3 LR3 {{ cr.mtiles }} ; INC LR4 1 ; BLT.S LR4 {{ cr.nm1 }} nloop ;;
    ADD LR2 LR2 {{ cr.tilestep }} ; INC LR1 1 ; BLT.S LR1 {{ cr.mtm1 }} tile ;;
    HALT ;;
