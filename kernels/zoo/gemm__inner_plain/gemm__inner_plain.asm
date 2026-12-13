{# Each output lane is a dot product for one input row. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR9 {{ cr.batchcount }} ;;
batch:
    SET LR13 CR0 ; SET LR14 {{ cr.pairs }} ;;
channel:
    SET LR15 {{ cr.tiles }} ; SET LR8 LR10 ;;
tile:
    SET LR6 CR0 ; SET LR7 {{ cr.positions }} ;;
    SUB LR7 LR7 LR11 ;;
    INC LR6 128 ;;
    BLT.S LR7 LR6 partial ;;
    SET LR7 LR6 ;;
partial:
    SET LR6 CR0 ;;
position:
    SET LR4 LR13 ; SET LR5 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR3 {{ cr.groups }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR5 1 ; DEC LR3 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    BNE LR3 CR0 chunk ;;
    ADD LR8 LR8 {{ cr.groups }} ; INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 position ;;
    BEQ LR15 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
stored:
    DEC LR15 1 ;;
    INC LR12 1 ; INC LR11 128 ; BNE LR15 CR0 tile ;;
    SET LR11 CR0 ; ADD LR13 LR13 {{ cr.lastk }} ; DEC LR14 1 ;;
    BNE LR14 CR0 channel ;;
    ADD LR10 LR10 {{ cr.batchstep }} ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
