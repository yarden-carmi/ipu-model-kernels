    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR14 CR0 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.n }} ; SET LR6 LR1 ;;
tile:
    BEQ {{ cr.chunks }} CR1 fast_tile ;;
    SET LR7 CR0 ;;
column:
    SET LR8 LR0 ; SET LR9 LR6 ; SET LR10 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    BEQ LR10 CR1 first_tail ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
more:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    BEQ LR10 CR1 last ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B more ;;
first_tail:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B next ;;
last:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ;;
next:
    ADD LR6 LR6 {{ cr.chunks }} ; INC LR7 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 store ;;
    BLT.S LR7 {{ cr.full }} column ;;
    B store ;;
fast_tile:
    SET LR11 {{ cr.full }} ;;
    BGT.S LR5 {{ cr.full }} fast_limit ;;
    SET LR11 LR5 ;;
fast_limit:
    DEC LR11 1 ; SET LR7 CR0 ; SET LR9 LR6 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
    DEC LR9 1 ;;
    DEC LR7 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1 ;;
    BEQ LR11 CR0 fast_last ;;
fast_loop:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR7 1 ; INC LR9 1 ; DEC LR11 1 ; BGT.S LR11 CR1 fast_loop ;;
fast_last:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ;;
    ADD LR6 LR6 LR7 ; SUB LR5 LR5 LR7 ;;
    INC LR6 1 ; DEC LR5 1 ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BNE LR5 CR0 tile ;;
    ADD LR0 LR0 {{ cr.chunks }} ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    ADD LR1 LR1 {{ cr.bgroup }} ; DEC LR3 1 ;;
    BNE LR3 CR0 group ;;
    HALT ;;
