{# One output element per row, broadcasting its input lane. #}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 LR11 ;;
batch:
    SET LR6 LR15 ; SET LR4 {{ cr.minusone }} ;;
channel:
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR7 {{ cr.m }} ;;
pixel:
    ADD LR2 LR8 LR9 ; SET LR12 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.tiles }} ;;
feature:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.tiles }} ; DEC LR12 1 ; BNE LR12 CR1 feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR7 1 ; BEQ LR7 CR1 channel_end ;;
    SUB LR4 LR4 LR14 ; INC LR13 1 ; BLT.S LR13 {{ cr.lanes }} pixel ;;
    SET LR13 CR0 ; INC LR9 1 ; B pixel ;;
channel_end:
    DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR8 LR8 LR1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
