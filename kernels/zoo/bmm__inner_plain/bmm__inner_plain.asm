{% if m % 2 == 0 and 2 <= n <= 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR15 {{ cr.n }} ;;
    INC LR10 128 ; DEC LR15 2 ;;
fast_group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
fast_head:
    SET LR4 {{ cr.rows_heads }}.L ;;
fast_pair:
    SET LR7 CR0 ; SET LR8 {{ cr.n }} ; SET LR9 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    ADD LR13 LR5 {{ cr.strides }}.L ; DEC LR7 1 ; DEC LR8 1 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
fast_column:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.H ; INC LR8 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR9 LR9 {{ cr.strides }}.H ; BLT.S LR7 LR15 fast_column ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.H ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR5 LR13 {{ cr.strides }}.L ; DEC LR4 2 ;;
    BNE LR4 CR0 fast_pair ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 fast_head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} fast_group ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR1 CR0 ;;
    INC LR10 128 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
pair:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR13 LR5 {{ cr.strides }}.L ; SET LR9 LR2 ;;
    BLE.S LR4 CR1 single ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ; SET LR6 LR15 ; B start ;;
single:
    SET LR6 {{ cr.n }} ;;
start:
    SET LR7 CR0 ; SET LR11 {{ cr.n }} ;;
column:
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    BEQ LR11 CR0 second ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; DEC LR11 1 ; B result ;;
second:
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ;;
result:
    INC LR7 1 ; DEC LR6 1 ; ADD LR9 LR9 {{ cr.strides }}.H ;;
    BNE LR11 CR0 no_reset ;;
    BNE LR6 {{ cr.n }} no_reset ;;
    SET LR9 LR2 ;;
no_reset:
    BEQ LR6 CR0 last ;;
    BLT.S LR7 LR10 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; SET LR7 CR0 ; B column ;;
last:
    BLE.S LR4 CR1 last_single ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
    ADD LR5 LR13 {{ cr.strides }}.L ; DEC LR4 2 ;;
    BGT.S LR4 CR0 pair ;;
    B next_head ;;
last_single:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; ADD LR5 LR5 {{ cr.strides }}.L ;;
next_head:
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
{% endif %}
