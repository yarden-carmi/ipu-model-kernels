    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ;;
column:
    SET LR8 LR0 ; SET LR9 LR7 ; SET LR10 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR2 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ds }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
reduce:
    BEQ LR10 {{ cr.chunks }} reduced ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR2 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.ds }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    B reduce ;;
reduced:
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR6 1 ; INC LR5 1 ;;
    BEQ LR6 LR11 full ;;
    BLT.S LR5 {{ cr.n }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    B nextrow ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR6 CR0 ;;
    BLT.S LR5 {{ cr.n }} column ;;
nextrow:
    ADD LR0 LR0 {{ cr.chunks }} ; INC LR4 1 ; SET LR5 CR0 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    HALT ;;
