{% macro product(first) %}
    MULT.RC.VE LR2 LR8 0 LR0 {{ cr.one_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.one_ds }}.L
{% endmacro %}
group:
    SET LR3 {{ cr.rows_heads }}.H ; SET LR4 LR1 ;;
head:
    SET LR5 {{ cr.rows_heads }}.L ;;
row:
    SET LR7 CR0 ;;
column:
    SET LR8 CR0 ; SET LR9 LR4 ; SET LR10 LR6 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ product(true) }} ; ADD LR9 LR9 {{ cr.bstep }} ; SET LR11 LR14 ;;
    DEC LR11 1 ; INC LR8 1 ;;
    BEQ LR11 CR0 column_done ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ product(false) }} ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR11 1 ; BEQ LR11 CR1 column_done ;;
    INC LR8 1 ; BLT.S LR8 LR15 reduce ;;
    SET LR8 CR0 ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; B reduce ;;
column_done:
    INC LR4 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.n }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ; SUB LR4 LR4 {{ cr.n }} ; ADD LR6 LR6 {{ cr.a_stride }} ;;
    DEC LR5 1 ;;
    BNE LR5 CR0 row ;;
    ADD LR4 LR4 {{ cr.n }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    INC LR2 1 ; INC LR13 1 ; ADD LR1 LR1 {{ cr.group_stride }} ;;
    BLT.S LR13 {{ cr.groups }} group ;;
    HALT ;;
