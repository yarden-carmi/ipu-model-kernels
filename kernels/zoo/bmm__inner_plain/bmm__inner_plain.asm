{# Dot products in output storage order, packing four heads per row group. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR8 LR1 ;;
    SET LR9 LR2 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
head:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR13 ;;
column:
    SET LR10 LR8 ; SET LR11 LR9 ; SET LR12 LR14 ;;
    LD.MULT R0 LR11 {{ cr.rhs_start }} ; BEQ LR12 CR1 first_tail ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ;;
more:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.rhs_start }} ; BEQ LR12 CR1 last_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; B more ;;
first_tail:
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B result ;;
last_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ;;
result:
    INC LR7 1 ; INC LR6 1 ; ADD LR9 LR9 {{ cr.bstride }} ;;
    BLT.S LR7 {{ cr.heads_pack }}.H no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR7 CR0 ;;
    INC LR3 1 ;;
no_store:
    BLT.S LR6 {{ cr.n }} column ;;
    ADD LR8 LR8 {{ cr.astep }} ; INC LR5 1 ;;
    SET LR10 LR5 ;;
    INC.MODP2 LR10 CR0 2 ;;
    BEQ LR10 CR0 end_group ;;
    BLT.S LR5 {{ cr.heads_pack }}.L head ;;
end_group:
    BEQ LR7 CR0 group_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m_limit }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR7 CR0 ;;
    INC LR3 1 ;;
group_done:
    BLT.S LR5 {{ cr.heads_pack }}.L head ;;
    ADD LR1 LR1 LR15 ; INC LR4 1 ; BLT.S LR4 {{ cr.m_limit }}.L row ;;
    ADD LR1 LR1 {{ cr.batch_a_extra }} ; ADD LR2 LR2 {{ cr.batch_b }} ; BLT.S LR2 {{ cr.b_end }} batch ;;
    HALT ;;
