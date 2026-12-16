    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR10 {{ cr.last }} ; DEC LR5 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;
