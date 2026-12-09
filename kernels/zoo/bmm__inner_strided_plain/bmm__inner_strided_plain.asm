    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 128 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ;;
tile:
    SET LR5 CR0 ;;
col:
    SET LR6 LR1 ; SET LR7 {{ cr.plane }} ; SET LR8 CR0 ;;
    ADD LR7 LR7 LR4 ;;
chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR6 1 ; INC LR8 1 ;;
    INC LR7 1 ; BEQ LR8 {{ cr.chunks }} last_chunk ;;
    BNE LR8 CR1 more_chunk ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; B chunk ;;
more_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; B chunk ;;
last_chunk:
    BNE LR8 CR1 last_add ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.ktail }}.L ; B next_col ;;
last_add:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ktail }}.L ;;
next_col:
    INC LR5 1 ; ADD LR4 LR4 {{ cr.width }} ; INC LR3 1 ;;
    BEQ LR3 {{ cr.n }} last_tile ;;
    BLT.S LR5 LR9 col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ntail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR1 LR1 {{ cr.width }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.m }} row ;;
    HALT ;;
