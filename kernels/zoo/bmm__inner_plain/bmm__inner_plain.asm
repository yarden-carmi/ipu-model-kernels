{# Keep the original K-lane dot product, but fill accumulator lanes in M
   order, one column and one M tile at a time. #}
{% macro dot(half, first=false) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }}
{%- endmacro %}
{% macro load_pair() -%}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }}
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ostore }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13
{%- endmacro %}
{% macro stream_dot(next, branch='') -%}
    {{ dot('H', true) }} ; INC LR7 1 ; ADD LR12 LR12 {{ cr.astride }}
    {%- if next %} ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0{% endif %}{{ branch }} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ;;
    DEC LR13 1 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh2 }}.H ;;
head:
    SET LR6 LR2 ; SET LR11 {{ cr.n }} ;;
column:
    SET LR12 LR5 ; SET LR4 {{ cr.mh2 }}.L ;;
tile:
    SET LR15 CR0 ; SET LR7 CR0 ;;
    INC LR15 128 ;;
    BLE.S LR4 LR15 tail_tile ;;
    B tile_ready ;;
tail_tile:
    SET LR15 LR4 ;;
tile_ready:
    BEQ LR14 CR1 stream ;;
row:
    SET LR8 LR12 ; SET LR9 LR6 ; SET LR10 LR14 ;;
    {{ load_pair() }} ; BEQ LR10 CR1 first_tail ;;
    {{ dot('L', true) }} ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
more:
    {{ load_pair() }} ; BEQ LR10 CR1 last ;;
    {{ dot('L') }} ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B more ;;
first_tail:
    {{ dot('H', true) }} ; B dot_done ;;
last:
    {{ dot('H') }} ;;
dot_done:
    ADD LR12 LR12 {{ cr.astride }} ; INC LR7 1 ;;
    BLT.S LR7 LR15 row ;;
    B tile_done ;;
stream:
    LD.MULT R0 LR6 {{ cr.rhs_start }} ; DEC LR7 1 ; DEC LR15 3 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
{% if m <= 32 %}
    {% for i in range(m) %}
    {{ stream_dot(not loop.last) }}
    {% endfor %}
{% else %}
    BLT.S LR15 LR7 stream_last ;;
stream_loop:
    {{ stream_dot(true, ' ; BLT.S LR7 LR15 stream_loop') }}
stream_last:
    {{ stream_dot(false) }}
{% endif %}
tile_done:
    DEC LR4 128 ;;
    BLE.S LR4 CR0 last_tile ;;
    {{ store('L') }} ; INC LR13 1 ; B tile ;;
last_tile:
    {{ store('H') }} ; INC LR13 1 ; DEC LR11 1 ; ADD LR6 LR6 {{ cr.bstride }} ;;
    BNE LR11 CR0 column ;;
    SET LR5 LR12 ; ADD LR2 LR2 {{ cr.headstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.groupend }} group ;;
    HALT ;;
