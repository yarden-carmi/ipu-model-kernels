    SET LR11 {{ cr.k }} ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
pair:
    SET LR9 LR2 ; SET LR12 {{ cr.col_pairs }} ; SET LR7 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ; SET LR8 {{ cr.n }} ; DEC LR7 1 ; LD.MULT R1 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.rhs_start }} LR0 ;;
columns:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.rhs_start }} LR0 ; BNE LR12 CR0 columns ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR4 2 ;;
    BNE LR4 CR0 pair ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
