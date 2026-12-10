    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; B tile ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
    SET LR7 CR0 ; SET LR8 LR2 ; SET LR9 LR5 ;;
col:
    SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR10 1 ;;
    BEQ LR10 {{ cr.chunks }} first_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR9 1 ;;
more:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR10 1 ;;
    BEQ LR10 {{ cr.chunks }} last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR9 1 ; B more ;;
first_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.ktail }}.H ; B next ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ktail }}.H ;;
next:
    ADD LR5 LR5 {{ cr.bstride }} ; INC LR4 1 ; INC LR7 1 ;;
    BEQ LR4 {{ cr.n }} last_tile ;;
    SET LR11 CR0 ; INC LR11 128 ;;
    SET LR8 LR2 ; SET LR9 LR5 ; BLT.S LR7 LR11 col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR2 LR2 {{ cr.astride }} ; INC LR3 1 ;;
    INC LR1 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    HALT ;;
