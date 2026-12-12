{# Both operands keep K on the lanes. Reduce directly into the output column
   slot rather than broadcasting a scalar from a transposed RHS. #}
{% macro dot(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }}
{%- endmacro %}
{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR6 LR2 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BEQ LR14 LR12 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ dot(half, first) }} ; INC LR7 1 ; ADD LR6 LR6 {{ cr.arows }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR7 LR12 {{ tag }}_loop ;;
{{ tag }}_last:
    {{ dot(half, first) }} ; INC LR7 1 ; INC LR8 1 ; INC LR2 1 ;;
    DEC LR9 1 ; B {{ 'store' if half == 'H' else 'more_chunks' }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ; SET LR11 {{ cr.plane }} ; SET LR14 CR0 ;;
    DEC LR14 2 ;;
head:
    SET LR4 CR0 ;;
row:
    SET LR5 LR11 ; SET LR13 {{ cr.tiles }} ;;
tile:
    SET LR2 LR5 ; SET LR8 LR1 ; SET LR9 {{ cr.chunks }} ;;
    SET LR12 {{ cr.col_bounds }}.L ; BNE LR13 CR1 first_chunk ;;
    SET LR12 {{ cr.col_bounds }}.H ;;
first_chunk:
    BEQ LR9 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_chunks:
    BEQ LR9 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    BEQ LR13 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR5 LR5 {{ cr.tile_step }} ; DEC LR13 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row ;;
    INC LR10 1 ;;
    BEQ LR10 {{ cr.b }} done ;;
    ADD LR11 LR11 {{ cr.plane }} ;;
    ADD LR11 LR11 {{ cr.plane }} ;;
    SUB LR1 LR11 {{ cr.plane }} ; B head ;;
done:
    HALT ;;
