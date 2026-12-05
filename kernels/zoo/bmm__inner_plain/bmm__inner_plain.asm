    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 127 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
pack:
    SET LR12 LR2 ; SET LR9 LR2 ; SET LR8 {{ cr.n }} ;;
    SET LR13 LR14 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
next:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ; DEC LR13 1 ; DEC LR8 1 ;;
    ADD LR9 LR9 {{ cr.strides }}.H ; BNE LR8 CR0 check ;;
    SET LR8 {{ cr.n }} ; SET LR9 LR12 ; ADD LR5 LR5 {{ cr.strides }}.L ;;
check:
    BEQ LR13 CR0 last_store ;;
    BLT.S LR7 LR10 next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B next ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR4 4 ;;
    BNE LR4 CR0 pack ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
