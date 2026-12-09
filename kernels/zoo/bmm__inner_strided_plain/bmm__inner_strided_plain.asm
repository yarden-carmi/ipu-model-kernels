    SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 {{ cr.b }} ;;
batch:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.tiles }} ; SET LR6 {{ cr.second }} ;;
tile:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ; BNE LR5 CR1 lane ;;
    SET LR8 {{ cr.last }} ;;
lane:
    SET LR9 LR1 ; SET LR10 LR6 ; SET LR11 {{ cr.width }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR11 CR1 last_chunk ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 1 ; DEC LR11 1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ; BNE LR11 CR1 chunk ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ;;
    ADD LR6 LR6 {{ cr.rowstep }} ; INC LR7 1 ;;
    BNE LR7 LR8 lane ;;
    BNE LR5 CR1 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR1 tile ;;
    ADD LR1 LR1 {{ cr.rowstep }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
