{# Dot products in the input layouts, two output rows per stored row. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR1 LR2 ; SET LR3 {{ cr.heads }}.L ;;
    {# skip the preceding heads of the stored projection #}
    SET LR7 {{ cr.width }}.H ;;
skip:
    ADD LR1 LR1 {{ cr.bstep }} ; DEC LR7 1 ; BNE LR7 CR1 skip ;;
head:
    SET LR4 {{ cr.rows }} ;;
    INC LR4 1 ;;
pair:
    SET LR5 CR0 ;;
row:
    SET LR6 LR1 ; SET LR7 {{ cr.cols }} ; SET LR11 CR1 ;;
    INC LR11 1 ;;
    BNE {{ cr.astep }} LR11 column ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; SET LR8 LR0 ;;
    INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
fast_column:
    SET LR9 LR6 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    INC LR9 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dotds }}.L ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR15 R0 0 LR14 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dotds }}.L ;;
    INC LR5 1 ; ADD LR6 LR6 {{ cr.bstep }} ; DEC LR7 1 ; BNE LR7 CR1 fast_column ;;
    B row_done ;;
column:
    SET LR8 LR0 ; SET LR9 LR6 ; SET LR10 {{ cr.astep }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dotds }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; BEQ LR10 CR1 dot_done ;;
dot_more:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dotds }}.L ; INC LR8 1 ; INC LR9 1 ;;
    DEC LR10 1 ; BNE LR10 CR1 dot_more ;;
dot_done:
    INC LR5 1 ; ADD LR6 LR6 {{ cr.bstep }} ; DEC LR7 1 ; BNE LR7 CR1 column ;;
row_done:
    ADD LR0 LR0 {{ cr.astep }} ; DEC LR4 1 ; BEQ LR4 CR1 store ;;
    BLT.S LR5 {{ cr.cols }} row ;;
    SET LR11 {{ cr.cols }} ;;
    ADD LR11 LR11 {{ cr.cols }} ;;
    BLT.S LR5 LR11 row ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outpair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; BNE LR4 CR0 pair ;;
    SET LR7 {{ cr.cols }} ;;
advance_head:
    ADD LR1 LR1 {{ cr.bstep }} ; DEC LR7 1 ; BNE LR7 CR1 advance_head ;;
    DEC LR3 1 ; BNE LR3 CR1 head ;;
    SET LR7 {{ cr.width }}.L ;;
advance_group:
    ADD LR2 LR2 {{ cr.bstep }} ; DEC LR7 1 ; BNE LR7 CR1 advance_group ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.heads }}.H group ;;
    HALT ;;
