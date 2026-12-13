    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
    BNE {{ cr.m }} CR1 group ;;
    BNE {{ cr.kchunks }} CR1 group ;;
    DEC LR2 1 ;;
fast_group:
    SET LR5 LR1 ; SET LR4 {{ cr.n }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR4 1 ; BEQ LR4 CR1 fast_last ;;
fast_column:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.dotwidth }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR1 fast_column ;;
fast_last:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.dotwidth }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 1 ; ADD LR1 LR1 {{ cr.bbatch }} ;;
    DEC LR3 1 ; BNE LR3 CR1 fast_group ;;
    HALT ;;
group:
    SET LR4 {{ cr.n }} ; SET LR5 LR1 ;;
column:
    SET LR6 LR0 ; SET LR7 {{ cr.m }} ;;
tile:
    SET LR8 CR0 ;;
row:
    SET LR9 LR6 ; SET LR10 LR5 ; SET LR11 {{ cr.kchunks }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotwidth }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 row_done ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ; DEC LR11 1 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dotwidth }}.L ; INC LR9 1 ; INC LR10 1 ; BNE LR11 CR0 more ;;
row_done:
    ADD LR6 LR6 {{ cr.kchunks }} ; INC LR8 1 ; DEC LR7 1 ; BEQ LR7 CR1 store ;;
    BLT.S LR8 {{ cr.lanes }} row ;;
store:
    BEQ LR7 CR0 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ;;
    BNE LR7 CR0 tile ;;
    ADD LR5 LR5 {{ cr.kchunks }} ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
