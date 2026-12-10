    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }}.L ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ; SET LR8 {{ cr.sizes }}.L ;;
row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR9 {{ cr.keybase }} ; SET LR10 CR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    ADD LR9 LR9 LR1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR11 {{ cr.sizes }}.H ; DEC LR10 1 ;;
    BEQ LR11 CR1 dot_last ;;
    DEC LR11 1 ;;
dot:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.dotds }}.L ; ADD LR9 LR9 {{ cr.step }} ; INC LR10 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; BLT.S CR1 LR11 dot ;;
dot_last:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.dotds }}.L ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dotds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR7 {{ cr.bias }} ;;
    MULT.VE LR15 CR1 0 LR0 {{ cr.dotds }}.H {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dotds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    ADD LR6 LR6 {{ cr.step }} ; INC LR7 1 ; INC LR5 1 ;;
    DEC LR8 1 ; BLT.S CR1 LR8 row ;;
    ADD LR2 LR2 {{ cr.heads }}.H ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR15 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
