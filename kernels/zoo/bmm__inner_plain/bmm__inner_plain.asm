    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ;;
outer:
    SET LR3 {{ cr.m }} ;;
row:
    SET LR4 LR14 ;;
column:
    SET LR5 CR0 ; SET LR6 LR1 ; SET LR7 LR2 ;;
    BNE {{ cr.chunks }} CR1 head ;;
    DEC LR5 1 ; SET LR12 {{ cr.heads }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    DEC LR12 1 ;;
fast_head:
    LD.MULT R0 LR7 {{ cr.in1 }} ; BEQ LR5 LR12 fast_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR5 1 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.rhshead }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; B fast_head ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR5 1 ;;
    B store ;;
head:
    SET LR8 LR6 ; SET LR9 LR7 ; SET LR10 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR9 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 chunk_done ;;
chunk:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; INC LR8 1 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR9 1 ; DEC LR10 1 ; BNE LR10 CR1 chunk ;;
chunk_done:
    ADD LR6 LR6 {{ cr.chunks }} ; ADD LR7 LR7 {{ cr.rhshead }} ; INC LR5 1 ; BLT.S LR5 {{ cr.heads }} head ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR2 LR2 {{ cr.chunks }} ; DEC LR4 1 ;;
    INC LR11 1 ; BNE LR4 CR0 column ;;
    SUB LR2 LR2 {{ cr.rhsrow }} ; ADD LR1 LR1 {{ cr.arow }} ; DEC LR3 1 ; BNE LR3 CR1 row ;;
    ADD LR2 LR2 {{ cr.rhsouter }} ; DEC LR15 1 ; BNE LR15 CR1 outer ;;
    HALT ;;
