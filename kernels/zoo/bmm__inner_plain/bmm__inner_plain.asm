    SET LR0 CR0 ; SET LR1 {{ cr.offset }} ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR4 {{ cr.n }} ;;
column:
    BNE {{ cr.achunks }} CR1 general_column ;;
    BGT.S {{ cr.m }} LR12 general_column ;;
    SET LR7 CR0 ; SET LR9 LR0 ; SET LR14 {{ cr.m }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR11 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    DEC LR14 1 ; BEQ LR14 CR1 fast_last ;;
fast_row:
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR7 1 ; INC LR9 1 ; DEC LR14 1 ; BGT.S LR14 CR1 fast_row ;;
fast_last:
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; INC LR7 1 ;;
    B last_block ;;
general_column:
    SET LR5 {{ cr.m }} ; SET LR6 LR0 ;;
block:
    SET LR7 CR0 ;;
row:
    SET LR8 {{ cr.achunks }} ; SET LR9 LR6 ; SET LR10 LR1 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR11 ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 row_done ;;
chunk:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR11 ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR8 1 ; BGT.S LR8 CR1 chunk ;;
row_done:
    INC LR7 1 ; ADD LR6 LR6 {{ cr.achunks }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 last_block ;;
    BLT.S LR7 LR12 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B block_next ;;
block_next:
    INC LR2 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.bchunks }} ; DEC LR4 1 ;;
    INC LR2 1 ;;
    BGT.S LR4 CR0 column ;;
    ADD LR0 LR0 {{ cr.batcharows }} ; DEC LR3 1 ;;
    BGT.S LR3 CR0 batch ;;
    HALT ;;
