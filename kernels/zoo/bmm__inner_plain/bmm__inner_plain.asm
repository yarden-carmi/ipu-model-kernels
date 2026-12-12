{# Dot products accumulate directly into successive packed output lanes. #}
    SET LR12 {{ cr.bstride }} ; BEQ LR8 CR0 generic ;;
    INC LR10 64 ;;
    BEQ LR10 {{ cr.n }} aligned_pairs ; INC LR10 64 ;;
    SET LR15 LR10 ;;
    DEC LR15 3 ; BEQ LR14 CR1 tile1_init ;;
    INC LR15 1 ; DEC LR14 2 ;;
    BEQ LR14 CR0 tile2_init ; INC LR14 2 ;;
generic:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh2 }}.H ;;
head:
    SET LR4 {{ cr.mh2 }}.L ; SET LR7 CR0 ;;
row:
    SET LR6 LR2 ; SET LR11 {{ cr.n }} ;;
column:
    BLE.S LR11 CR1 single_column ;;
    SET LR8 LR15 ;;
    DEC LR8 1 ;;
    BEQ LR7 LR8 single_column ;;
    B paired_column ;;
single_column:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 LR14 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; BEQ LR10 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
more:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; BEQ LR10 CR1 last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B more ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B dot_done ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ;;
dot_done:
    INC LR7 1 ; ADD LR6 LR6 LR12 ; DEC LR11 1 ;;
    BNE LR7 LR15 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; SET LR7 CR0 ;;
    INC LR13 1 ;;
no_store:
    BNE LR11 CR0 column ;;
    ADD LR5 LR5 {{ cr.astride }} ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    BEQ LR7 CR0 head_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ostore }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ;;
head_done:
    ADD LR2 LR2 {{ cr.headstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.groupend }} group ;;
    HALT ;;

{# Two adjacent columns share each loaded A chunk. #}
{% macro pair_dot(half, first) %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    ADD LR9 LR9 LR12 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ;;
    DEC LR7 1 ; SUB LR9 LR9 LR12 ;;
{% endmacro %}
paired_column:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 LR14 ;;
    BEQ LR10 CR1 pair_first_tail ;;
    {{ pair_dot('L', true) }}
    INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
pair_more:
    BEQ LR10 CR1 pair_last ;;
    {{ pair_dot('L', false) }}
    INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B pair_more ;;
pair_first_tail:
    {{ pair_dot('H', true) }}
    B pair_done ;;
pair_last:
    {{ pair_dot('H', false) }}
pair_done:
    INC LR7 1 ; ADD LR6 LR6 LR12 ; DEC LR11 1 ; B dot_done ;;

{% macro dot(slot, lane, half, first) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} {{ lane }} {{ cr.widths }}.{{ half }}
{%- endmacro %}

{# For two 64-lane queries per output row, reuse each RHS load.
   Issue sixteen columns per loop and peel the final sixteen so no
   load crosses the head boundary. #}
{% set pair_block = 16 %}
{% macro pipelined_pair(half, first, backedge='') %}
    {{ dot('LR0', 'LR7', half, first) }} ; INC LR7 1 ;;
    {{ dot('LR10', 'LR8', half, first) }} ; INC LR8 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR9 LR9 {{ cr.bstride }} ; {% if backedge %}BLT.S LR7 LR15 {{ backedge }} ;{% endif %} ;;
{% endmacro %}
{% macro pair_columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR8 {{ cr.n }} ; SET LR9 LR6 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; {% if half == 'L' %}DEC LR11 1 ;{% endif %} ;;
{{ tag }}_loop:
    {% for col in range(pair_block) %}
    {{ pipelined_pair(half, first, tag ~ '_loop' if col == pair_block - 1 else '') }}
    {% endfor %}
    {% for col in range(pair_block - 1) %}
    {{ pipelined_pair(half, first) }}
    {% endfor %}
    {{ dot('LR0', 'LR7', half, first) }} ; INC LR7 1 ; INC LR5 1 ; INC LR6 1 ;;
    {{ dot('LR10', 'LR8', half, first) }} ; INC LR8 1 ; INC LR13 1 ;
    {% if half == 'L' and first %} BEQ LR11 CR1 aligned_more_tail {% elif half == 'L' %} BNE LR11 CR1 aligned_more_full {% else %} B aligned_store {% endif %} ;;
{% endmacro %}

aligned_pairs:
    SET LR15 {{ cr.n }} ; SET LR12 CR0 ;;
    DEC LR15 {{ pair_block + 1 }} ;;
aligned_group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh2 }}.H ;;
aligned_head:
    SET LR4 {{ cr.mh2 }}.L ;;
aligned_pair:
    SET LR6 LR2 ; ADD LR13 LR5 {{ cr.astride }} ; SET LR11 LR14 ; BNE LR14 CR1 aligned_first_full ;;
    {{ pair_columns('aligned_first_tail', 'H', true) }}
    {{ pair_columns('aligned_first_full', 'L', true) }}
    {{ pair_columns('aligned_more_full', 'L', false) }}
    {{ pair_columns('aligned_more_tail', 'H', false) }}
aligned_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; SET LR5 LR13 ; DEC LR4 2 ;;
    BNE LR4 CR0 aligned_pair ; INC LR12 1 ;;
    ADD LR2 LR2 {{ cr.headstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 aligned_head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.groupend }} aligned_group ;;
    HALT ;;

{# Stream across the segments of each packed tile. Two-chunk dots keep
   both query chunks resident and interleave the RHS chunk streams. #}
{% macro segment(tag, two, full) %}
{{ tag }}:
    {{ dot('LR0', 'LR7', 'L' if two else 'H', true) }} ; INC LR7 1 ;
    {% if two %}
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR9 LR9 LR12 ;;
    {{ dot('LR10', 'LR7', 'H', false) }} ;
    {% endif %}
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; ADD LR8 LR8 LR12 ; BLT.S LR7 {{ 'LR15' if full else 'LR11' }} {{ tag }} ;;
    {{ dot('LR0', 'LR7', 'L' if two else 'H', true) }} ; INC LR7 1 ;
    {% if two %}
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR9 LR9 LR12 ;;
    {{ dot('LR10', 'LR7', 'H', false) }} ;
    {% endif %}
{% endmacro %}
{% macro tile_path(tag, two) %}
{{ tag }}_init:
    SET LR6 {{ cr.n }} ; DEC LR13 1 ;;
    DEC LR6 {{ 2 if two else 3 }} ;;
{{ tag }}_group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh2 }}.H ;;
{{ tag }}_head:
    SET LR4 {{ cr.mh2 }}.L ; SET LR11 LR6 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ tag }}_row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR8 LR2 ; DEC LR4 1 ;
    {% if two %}
    ADD LR14 LR5 CR1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR10 ; ADD LR9 LR2 CR1 ;
    {% endif %}
    BLT.S LR11 LR15 {{ tag }}_short_prep ;;
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; {% if two %} SUB LR9 LR9 LR12 ; {% endif %} ;;
    {{ segment(tag ~ '_full', two, true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; BNE LR11 LR15 {{ tag }}_split ;;
    ADD LR5 LR5 {{ cr.astride }} ; SET LR11 LR6 ; DEC LR7 128 ; BNE LR4 CR0 {{ tag }}_row ;;
    ADD LR2 LR2 {{ cr.headstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 {{ tag }}_head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.groupend }} {{ tag }}_group ;;
    HALT ;;
{{ tag }}_split:
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; ADD LR8 LR8 LR12 ; DEC LR7 128 ; DEC LR11 128 ; B {{ tag }}_short ;;
{{ tag }}_short_prep:
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; {% if two %} SUB LR9 LR9 LR12 ; {% endif %} ;;
    {{ segment(tag ~ '_short', two, false) }}
    ADD LR5 LR5 {{ cr.astride }} ; ADD LR11 LR11 {{ cr.n }} ; B {{ tag }}_row ;;
{% endmacro %}

{{ tile_path('tile1', false) }}
{{ tile_path('tile2', true) }}
