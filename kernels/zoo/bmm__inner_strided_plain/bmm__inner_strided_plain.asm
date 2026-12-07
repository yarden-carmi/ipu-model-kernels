    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
row:
    SET LR7 {{ cr.offset }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
column:
    ADD LR10 LR1 CR0 ; ADD LR11 LR7 CR0 ; SET LR12 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR12 1 ;;
    BEQ LR12 CR0 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR12 1 ;;
    BEQ LR12 CR0 last ;;
reduce:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR12 1 ;;
    BNE LR12 CR0 reduce ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ds }}.H ; B advance ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.H ;;
advance:
    INC LR8 1 ; ADD LR7 LR7 {{ cr.blocks }} ; INC LR9 1 ;;
    BLT.S LR8 {{ cr.n }} more ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ADD LR1 LR1 {{ cr.blocks }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    HALT ;;
more:
    BLT.S LR9 {{ cr.width }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR9 CR0 ; INC LR2 1 ; B column ;;
