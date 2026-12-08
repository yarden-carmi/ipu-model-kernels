{# Traverse groups, heads, rows, output tiles, and reduction chunks.
   Each loaded A chunk is reused for all columns in an output tile. #}
{% macro columns(tag, half, first) %}
{{ tag }}:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR9 LR7 ; SET LR11 CR0 ; SET LR13 LR12 ;;
    DEC LR11 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ cr.widths }}.{{ half }} ; INC LR11 1 ; DEC LR13 1 ; ADD LR9 LR9 {{ cr.bstride }} ;;
    BEQ LR13 CR0 {{ tag }}_end ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; B {{ tag }}_loop ;;
{{ tag }}_end:
    INC LR8 1 ; INC LR7 1 ; DEC LR10 1 ; B chunk_dispatch ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR14 {{ cr.groups_heads }}.H ;;
    DEC LR4 1 ;;
group:
    SET LR2 LR1 ; SET LR15 {{ cr.groups_heads }}.L ;;
head:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.n }} ; SET LR7 LR2 ;;
tile:
    SET LR12 LR6 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLE.S LR12 LR13 tile_ready ;;
    SET LR12 LR13 ;;
tile_ready:
    SET LR8 LR3 ; SET LR10 {{ cr.chunks }} ;;
    BEQ LR10 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
chunk_dispatch:
    BEQ LR10 CR0 store ;;
    BEQ LR10 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BGT.S LR6 LR13 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    ADD LR3 LR3 {{ cr.chunks }} ; DEC LR5 1 ;;
    BGT.S LR5 CR0 row ;;
    SET LR2 LR9 ;;
    SUB LR2 LR2 {{ cr.chunks }} ;;
    INC LR2 1 ;;
    DEC LR15 1 ;;
    BGT.S LR15 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ; DEC LR14 1 ;;
    BGT.S LR14 CR0 group ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; DEC LR6 128 ;;
    SET LR7 LR9 ;;
    SUB LR7 LR7 {{ cr.chunks }} ;;
    INC LR7 1 ; B tile ;;
