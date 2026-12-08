{# Dot products reuse the original K-contiguous A layout. B is also
   K-contiguous, so each dot consumes whole rows without shifted windows. #}
    SET LR0 CR0 ; SET LR1 LR14 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
group:
    SET LR4 {{ cr.mh }}.H ; SET LR5 LR1 ;;
head:
    SET LR6 {{ cr.mh }}.L ;;
row:
    SET LR7 LR5 ; SET LR8 {{ cr.n }} ;;
    BNE {{ cr.outds }}.H CR0 fast_row ;;
tile:
    SET LR9 CR0 ;;
column:
    SET LR10 LR0 ; SET LR11 LR7 ; SET LR12 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    BEQ LR12 CR1 first_tail ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ;;
more:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    BEQ LR12 CR1 last_tail ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ds }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; B more ;;
first_tail:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.H ; B next_column ;;
last_tail:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ds }}.H ;;
next_column:
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR9 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 last_tile ;;
    BLT.S LR9 LR13 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR0 LR0 {{ cr.chunks }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR5 LR5 {{ cr.head_stride }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;

{# For a single K chunk, retain the A vector and pipeline B columns. #}
fast_row:
    SET LR9 CR0 ; SET LR12 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    DEC LR9 1 ; INC LR12 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR8 CR1 fast_last ;;
fast_loop:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.H ; LD.MULT R0 LR7 {{ cr.in1 }} ; ADD LR7 LR7 {{ cr.chunks }} ; INC LR9 1 ; DEC LR8 1 ; BGT.S LR8 LR12 fast_loop ;;
fast_last:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds }}.H ; INC LR9 1 ; B last_tile ;;
