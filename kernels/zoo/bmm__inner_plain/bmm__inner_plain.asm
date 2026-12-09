    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
head:
    SET LR4 CR0 ;;
group:
    SET LR5 CR0 ;;
row:
    BNE {{ cr.chunks }} CR1 generic_row ;;
    BLT.S {{ lr.lanes }} {{ cr.n }} generic_row ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR12 ; SET LR8 LR1 ; SET LR10 {{ cr.n }} ; SET LR7 CR0 ;;
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; DEC LR7 1 ;;
fast_col:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; LD.MULT R0 LR8 {{ cr.rhs_start }} ; INC LR8 1 ; INC LR7 1 ; DEC LR10 1 ; BNE LR10 CR1 fast_col ;;
    B final_store ;;
generic_row:
    SET LR6 CR0 ;;
tile:
    SET LR7 CR0 ; ADD LR8 LR1 LR6 ;;
col:
    SET LR9 LR0 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR8 {{ cr.rhs_start }} ;;
    BEQ LR10 {{ cr.last_chunk }} first_tail ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR9 1 ; INC LR8 1 ; INC LR10 1 ;;
chunk:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR8 {{ cr.rhs_start }} ;;
    BEQ LR10 {{ cr.last_chunk }} last_chunk ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR9 1 ; INC LR8 1 ; INC LR10 1 ; B chunk ;;
last_chunk:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ; B chunk_done ;;
first_tail:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B chunk_done ;;
chunk_done:
    INC LR7 1 ; INC LR8 1 ; ADD LR6 LR6 {{ cr.chunks }} ;;
    BEQ LR6 {{ lr.col_end }} final_store ;;
    BLT.S LR7 {{ lr.lanes }} col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    ADD LR0 LR0 {{ cr.chunks }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR1 LR1 {{ cr.group_stride }} ; INC LR4 1 ;;
    BLT.S LR4 {{ lr.groups }} group ;;
    SUB LR1 LR1 {{ lr.all_groups }} ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.head_stride }} ; BLT.S LR3 {{ cr.heads }} head ;;
    HALT ;;
