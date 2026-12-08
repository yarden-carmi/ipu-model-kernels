{# Dot products use the handed K-lane layouts directly. #}
{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR8 CR0 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    DEC LR8 1 ;;
{{ tag }}_loop:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.widths }}.{{ half }} ; INC LR8 1 ; ADD LR9 LR9 {{ cr.strides }}.H ;;
    BLT.S LR8 LR15 {{ tag }}_loop ;;
    INC LR7 1 ; INC LR12 1 ; DEC LR11 1 ;
    {% if first %} B more_dispatch {% elif half == 'L' %} B more_dispatch {% else %} B store {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh }}.H ;;
head:
    SET LR4 {{ cr.mh }}.L ;;
row:
    SET LR10 LR2 ; SET LR13 {{ cr.n }} ;;
tile:
    SET LR15 LR13 ; SET LR7 LR5 ; SET LR12 LR10 ;;
    SET LR11 {{ cr.chunks }} ;;
    BLE.S LR15 LR14 tile_width ;;
    SET LR15 LR14 ;;
tile_width:
    DEC LR15 1 ;;
    BEQ LR11 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_dispatch:
    BEQ LR11 CR0 store ;;
    BEQ LR11 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    BGT.S LR13 LR14 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
    ADD LR5 LR5 {{ cr.strides }}.L ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    SUB LR2 LR9 {{ cr.chunks }} ; DEC LR3 1 ;;
    INC LR2 1 ; BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.rhsend }} group ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR13 128 ; SUB LR10 LR9 {{ cr.chunks }} ;;
    INC LR6 1 ;;
    INC LR10 1 ; B tile ;;
