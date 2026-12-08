    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR0 1 ;;
    INC LR15 127 ;;
group:
    SET LR2 LR1 ; SET LR12 {{ cr.heads }} ;;
head:
    SET LR11 LR2 ; SET LR6 {{ cr.m }} ;;
row_group:
    SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
row:
    SET LR10 LR4 ; SET LR8 {{ cr.n }} ;;
    BEQ LR6 CR0 zero_row ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
column:
    MULT.RC.VV LR3 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.L ; LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR9 1 ; INC LR10 1 ; DEC LR8 1 ;;
    BNE LR9 LR15 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
not_full:
    BNE LR8 CR0 column ;;
    ADD LR3 LR3 {{ cr.k }} ; DEC LR6 1 ;;
    BLT.S LR15 LR3 query_wrap ;;
    B row_done ;;
query_wrap:
    DEC LR3 128 ; INC LR11 1 ; B row_done ;;
zero_row:
    MULT.RC.VE LR14 CR0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.L ; INC LR9 1 ; DEC LR8 1 ;;
    BNE LR9 LR15 zero_not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
zero_not_full:
    BNE LR8 CR0 zero_row ;;
row_done:
    INC LR7 1 ; BLT.S LR7 LR5 row ;;
    BLT.S LR9 CR0 group_stored ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ;;
group_stored:
    BNE LR6 CR0 row_group ;;
    ADD LR4 LR4 {{ cr.n }} ; SET LR2 LR11 ; DEC LR12 1 ;;
    BEQ LR12 CR0 group_done ;;
    B head ;;
group_done:
    ADD LR1 LR1 {{ cr.group_rows }} ; DEC LR13 1 ; SET LR3 CR0 ;;
    BNE LR13 CR0 group ;;
    HALT ;;
