    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR7 LR15 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR2 {{ cr.factor }} LR10 ;;
    LD.MASK LR2 {{ cr.mask }} ;;
head:
    SET LR6 LR13 ; SET LR9 CR0 ; SET LR8 LR0 ;;
row:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR2 ; ADD LR1 LR0 {{ cr.offset }} ; SET LR5 CR0 ; SET LR11 LR14 ;;
    DEC LR5 1 ; BEQ LR3 CR0 dot_low ;;
dot_high:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.fullds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.fullds }}.L ; ADD LR1 LR1 {{ cr.step }} ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 dot_high ;;
    B dot_done ;;
dot_low:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR2 R0 1 LR2 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dotds }}.L ; ADD LR1 LR1 {{ cr.step }} ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 dot_low ;;
dot_done:
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.temp }} ;;
    MULT.RC.VV LR10 R0 1 LR2 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR9 {{ cr.bias }} ;;
    MULT.VE LR10 CR1 1 LR2 {{ cr.outds }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR9 1 ; ADD LR8 LR8 {{ cr.step }} ;;
    DEC LR6 1 ; BNE LR6 CR1 row ;;
    DEC LR7 1 ; BEQ LR7 CR1 done ;;
    BNE LR3 CR0 next_pair ;;
    INC LR3 64 ; B head ;;
next_pair:
    SET LR3 CR0 ; INC LR0 1 ; B head ;;
done:
    HALT ;;
