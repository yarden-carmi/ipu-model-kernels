{# A row and a transposed RHS column form a dot product; output lanes
   represent consecutive columns. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR6 {{ cr.m }} ;;
row:
    BNE {{ cr.short_dot }} CR0 dot_four ;;
    BLT.S LR14 {{ cr.n }} generic_row ;;
    SET LR7 CR0 ; SET LR10 {{ cr.chunks }} ;;
    BEQ LR10 CR1 opt_first_tail ;;
    B opt_first_full ;;
generic_row:
    SET LR7 CR0 ; SET LR8 LR5 ; SET LR9 {{ cr.n }} ;;
column:
    SET LR10 LR2 ; SET LR11 LR8 ; SET LR12 {{ cr.chunks }} ;;
chunk:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    BEQ LR12 CR1 last_chunk ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' }} LR7 {{ cr.widths }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ;;
more:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    BEQ LR12 CR1 last_more ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; B more ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B next_column ;;
last_more:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ;;
next_column:
    INC LR7 1 ; ADD LR8 LR8 {{ cr.bstride }} ; DEC LR9 1 ;;
    BEQ LR7 LR14 store_full ;;
    BNE LR9 CR0 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B row_done ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR7 CR0 ;;
    INC LR3 1 ;;
    BNE LR9 CR0 column ;;
row_done:
    ADD LR2 LR2 {{ cr.astride }} ; DEC LR6 1 ;;
    BNE LR6 CR0 row ;;
    ADD LR5 LR5 {{ cr.batchstride }} ; BNE LR3 LR15 batch ;;
    HALT ;;
{% macro opt_columns(tag, width, first, tail) %}
{{ tag }}:
    ADD LR9 LR5 LR7 ; ADD LR8 LR2 LR7 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR11 {{ cr.n }} ;;
    SET LR8 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.bstride }} ;;
    DEC LR8 1 ; DEC LR11 3 ; BEQ {{ cr.n }} CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.widths }}.{{ width }} ; INC LR8 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.bstride }} ; BLT.S LR8 LR11 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.widths }}.{{ width }} ; INC LR8 1 ; INC LR7 1 ; DEC LR10 1 ;;
    {% if tail %}B opt_store{% else %}BEQ LR10 CR1 opt_more_tail{% endif %} ;;
    {% if not tail %}B opt_more_full ;;{% endif %}
{% endmacro %}
    {{ opt_columns('opt_first_full', 'L', true, false) }}
    {{ opt_columns('opt_first_tail', 'H', true, true) }}
    {{ opt_columns('opt_more_full', 'L', false, false) }}
    {{ opt_columns('opt_more_tail', 'H', false, true) }}
opt_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B row_done ;;

{# Unroll the four-chunk, single-column reduction. Keep the partial
   sums in one accumulator lane until the output store. #}
dot_four:
    SET LR10 LR2 ; SET LR11 LR5 ;;
{% for chunk in range(4) %}
{% set width = 'H' if chunk == 3 else 'L' %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if chunk == 0 else '' }} LR0 {{ cr.widths }}.{{ width }} ; {% if chunk < 3 %}INC LR11 1 ; INC LR10 1 ;{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B row_done ;;
