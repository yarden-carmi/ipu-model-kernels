{# Dot products in stored order: each input column is a row, and the
   folded weights select the stored lanes belonging to one viewed row. #}
    SET LR0 CR0 ; SET LR1 {{ cr.batches }} ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR13 128 ; INC LR14 128 ; INC LR15 128 ;;
    INC LR14 128 ; INC LR15 128 ;;
    INC LR15 128 ;;
batch:
    SET LR3 {{ cr.nm1 }} ; SET LR4 CR1 ;;
channel:
    SET LR5 {{ cr.qm1 }} ; SET LR6 LR4 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
group:
    SET LR7 {{ cr.km1 }} ; ADD LR8 LR2 LR9 ; SET LR12 LR6 ;;
    LD.MULT.CYCLIC LR12 {{ cr.w }} LR13 ; INC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.w }} LR14 ; INC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.w }} LR15 ; INC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ; INC LR12 1 ;;
column:
    LD.MULT R0 LR0 {{ cr.w }} ; INC LR11 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ; BNE LR11 {{ cr.lastlane }} next_column ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
next_column:
    DEC LR7 1 ; BNE LR7 CR0 column ;;
    INC LR6 5 ; DEC LR5 1 ; BNE LR5 CR0 group ;;
    SET LR4 LR6 ; DEC LR3 1 ; BNE LR3 CR0 channel ;;
    ADD LR2 LR2 {{ cr.batchstride }} ; DEC LR1 1 ; BNE LR1 CR0 batch ;;
    HALT ;;
