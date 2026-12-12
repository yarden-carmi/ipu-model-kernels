    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ; SET LR7 LR2 ;;
tile:
    BEQ {{ cr.arows }} CR1 fast_tile ;;
    SET LR8 CR0 ;;
column:
    SET LR9 LR1 ; SET LR10 LR7 ; SET LR11 {{ cr.arows }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    BEQ LR11 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR11 1 ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    BEQ LR11 CR1 more_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.widths }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR11 1 ; B more ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.H ; B next_column ;;
more_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.widths }}.H ;;
next_column:
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR6 1 ;;
    BEQ LR6 {{ cr.n }} store_tail ;;
    BLT.S LR8 LR15 column ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
fast_tile:
    SET LR12 {{ cr.n }} ; SET LR8 CR0 ;;
    SUB LR12 LR12 LR6 ;;
    BLT.S LR12 LR15 fast_count ;;
    SET LR12 LR15 ;;
fast_count:
    DEC LR12 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR12 CR0 fast_last ;;
fast_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.H ; INC LR8 1 ; INC LR7 1 ; DEC LR12 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BNE LR12 CR1 fast_loop ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.H ; INC LR8 1 ; INC LR7 1 ;;
    ADD LR6 LR6 LR8 ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.n }} store_tail ;;
    B full_store ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR1 LR1 {{ cr.arows }} ; INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
