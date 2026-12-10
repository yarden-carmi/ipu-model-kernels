{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR8 LR12 ; SET LR9 LR11 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; INC LR7 1 ; DEC LR8 1 ; ADD LR9 LR9 {{ cr.strides }}.H ; BEQ LR8 CR1 {{ tag }}_last ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; B {{ tag }}_loop ;;
{{ tag }}_last:
    INC LR5 1 ; INC LR11 1 ;
    {% if half == 'L' %} DEC LR10 1 ; B more_dispatch {% else %} B store {% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
row:
    SET LR13 LR2 ; SET LR14 {{ cr.n }} ;;
tile:
    SET LR12 LR14 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLE.S LR12 LR15 tile_ready ;;
    SET LR12 LR15 ;;
tile_ready:
    SET LR11 LR13 ; SET LR10 {{ cr.strides }}.L ;;
    BEQ LR10 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_dispatch:
    BEQ LR10 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    BGT.S LR14 LR15 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR14 128 ;
    SUB LR5 LR5 {{ cr.strides }}.L ;;
advance_tile:
    ADD LR13 LR13 {{ cr.strides }}.H ; DEC LR15 1 ; BNE LR15 CR1 advance_tile ;;
    B tile ;;
