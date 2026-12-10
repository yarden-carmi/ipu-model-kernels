    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ;;
column:
    SET LR5 LR1 ; SET LR6 LR3 ; SET LR7 {{ cr.chunks }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full }}.L ; INC LR5 1 ; INC LR6 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 result ;;
reduce:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR5 1 ; INC LR6 1 ; DEC LR7 1 ; BNE LR7 CR1 reduce ;;
result:
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.n }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR0 1 ;;
    INC LR2 1 ; BLT.S LR0 {{ cr.m }} row ;;
    HALT ;;
