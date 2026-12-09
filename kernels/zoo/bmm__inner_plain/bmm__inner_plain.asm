{# Each output row is accumulated by dot products, in tiles of 128 columns.
   The RHS uses the inherited reduction-lane layout. #}
{% macro scan(tag, first, half) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; INC LR7 1 ; ADD LR9 LR9 {{ cr.strides }}.H ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; BLT.S LR7 LR8 {{ tag }}_loop ;;
    INC LR13 1 ; INC LR12 1 ; DEC LR11 1 ; B dispatch ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
group:
    SET LR2 LR1 ; SET LR5 LR10 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
row:
    SET LR12 LR2 ; SET LR15 {{ cr.n }} ;;
tile:
    SET LR11 LR14 ; SET LR13 LR5 ; SET LR8 LR15 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR8 LR7 tile_counted ;;
    SET LR8 LR7 ;;
tile_counted:
    DEC LR8 1 ; BEQ LR11 CR1 first_tail ;;
    {{ scan('first_full', true, 'L') }}
    {{ scan('first_tail', true, 'H') }}
dispatch:
    BEQ LR11 CR0 store ;;
    BEQ LR11 CR1 more_tail ;;
    {{ scan('more_full', false, 'L') }}
    {{ scan('more_tail', false, 'H') }}
store:
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR7 LR15 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    B row_done ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    SUB LR12 LR12 LR14 ; SET LR13 {{ cr.strides }}.H ; DEC LR15 128 ;;
    {% for i in range(7) %} ADD LR13 LR13 LR13 ;; {% endfor %}
    ADD LR12 LR12 LR13 ; B tile ;;
row_done:
    ADD LR5 LR5 {{ cr.strides }}.L ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; ADD LR5 LR5 {{ cr.agroup }}.H ;;
    DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ; ADD LR10 LR10 {{ cr.agroup }}.L ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
