{# Stream packed pairs of RHS rows, broadcasting each query element. #}
    INC LR10 128 ; INC LR9 64 ; INC LR7 127 ;;
    SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
row:
    SET LR12 LR2 ; SET LR11 LR14 ; SET LR13 LR5 ;;
    SET LR8 CR0 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR10 ;;
    INC LR12 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    MULT.RC.VE LR9 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; DEC LR11 1 ; BEQ LR11 CR1 finish ;;
loop:
    BNE LR8 LR7 loaded_a ;;
    INC LR13 1 ;;
    SET LR8 CR0 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
loaded_a:
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR10 ;;
    INC LR12 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE LR9 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; DEC LR11 1 ; BNE LR11 CR1 loop ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR5 LR5 {{ cr.a_stride }} ; DEC LR4 1 ;;
    INC LR6 1 ; BNE LR4 CR0 row ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
