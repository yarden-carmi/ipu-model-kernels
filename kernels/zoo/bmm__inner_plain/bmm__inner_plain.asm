    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ; SET LR8 LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ {{ cr.arows }} CR1 fast_tile ;;
tile:
    SET LR9 CR0 ;;
column:
    SET LR10 LR1 ; SET LR11 LR8 ; SET LR12 {{ cr.arows }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; BEQ LR12 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ;;
more:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; BEQ LR12 CR1 last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ds }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; B more ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.kd }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.kd }}.H ; B next ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.kd }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.kd }}.H ;;
next:
    INC LR9 1 ; ADD LR8 LR8 {{ cr.arows }} ; INC LR6 1 ;;
    BEQ LR9 LR15 store ;;
    BLT.S LR6 LR14 column ;;
store:
    BLT.S LR6 LR14 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    INC LR4 1 ;;
    BGE.S LR6 LR14 row_done ;;
    BEQ {{ cr.arows }} CR1 fast_tile ;;
    B tile ;;
row_done:
    ADD LR1 LR1 {{ cr.arows }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
fast_tile:
    SET LR9 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    DEC LR9 1 ; INC LR13 126 ;;
fast_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.kd }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.kd }}.H ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; INC LR9 1 ; INC LR6 1 ; BLT.S LR9 LR13 fast_loop ;;
    B store ;;
