    SET LR0 CR0 ; SET LR1 CR1 ; SET LR4 CR0 ; BNE {{ cr.m }} CR1 general ;;
    SET LR2 CR1 ; SET LR3 CR1 ; INC LR4 4 ; BNE {{ cr.n }} CR1 general ;;
    INC LR2 1 ; INC LR3 2 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BNE {{ cr.chunks }} LR4 general ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.ds }}.L ; LD.MULT R1 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.ds }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.ds }}.L ; LD.MULT R1 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.ds }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
general:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; B tile ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
    SET LR6 CR0 ;;
dot:
    SET LR7 LR1 ; SET LR8 LR5 ; SET LR9 {{ cr.chunks }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ds }}.L ; INC LR7 1 ; INC LR8 1 ; DEC LR9 1 ;;
    BEQ LR9 CR0 dot_done ;;
reduce:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.ds }}.L ; INC LR7 1 ; INC LR8 1 ; DEC LR9 1 ; BGT.S LR9 CR1 reduce ;;
dot_done:
    ADD LR5 LR5 {{ cr.chunks }} ; INC LR4 1 ; INC LR6 1 ;;
    BEQ LR4 {{ cr.n }} last ;;
    BLT.S LR6 {{ cr.width }} dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR3 1 ;;
    INC LR2 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    HALT ;;
