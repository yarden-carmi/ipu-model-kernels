    SET LR0 CR0 ; SET LR3 CR0 ; SET LR15 {{ cr.out0_d0 }} ;;
    DEC LR3 1 ; SET LR7 {{ cr.start }} ;;
batch:
    SET LR9 CR0 ; SET LR10 {{ cr.n }} ;;
channel:
    SET LR11 LR9 ; SET LR4 LR7 ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR14 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ; SET LR2 CR0 ;;
    SET LR5 LR4 ; SET LR6 {{ cr.m }} ;;
    SUB LR5 LR5 {{ cr.pitch }} ; DEC LR2 1 ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    BEQ LR6 CR0 final ;;
pixel:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ; DEC LR6 1 ; BNE LR6 CR1 pixel ;;
final:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR4 1 ; DEC LR14 1 ; BNE LR14 CR1 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    SET LR9 LR11 ;;
    INC LR9 1 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR7 LR7 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
