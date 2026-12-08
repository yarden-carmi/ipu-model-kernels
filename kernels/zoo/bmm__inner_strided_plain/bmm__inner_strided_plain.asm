{# Both operands are rows of the same stored tensor. Reduce each K chunk
   into the output lane corresponding to the first operand's row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 {{ cr.plane }} ; SET LR13 CR1 ; DEC LR1 1 ;;
column:
    SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
    SET LR6 CR1 ; SET LR7 LR4 ; SET LR8 LR3 ;;
chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR9 LR7 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.m }} ; SET LR12 CR0 ;;
    SUB LR11 LR11 LR5 ; INC LR12 128 ;;
    BLT.S LR11 LR12 count_ready ;;
    SET LR11 LR12 ;;
count_ready:
    DEC LR10 1 ; SUB LR9 LR9 {{ cr.rowstep }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.rowstep }} ;;
    BEQ LR6 {{ cr.blocks }} tail_chunk ;;
    BNE LR6 CR1 more_full ;;
    B first_full ;;
tail_chunk:
    BNE LR6 CR1 more_tail ;;
    B first_tail ;;
{% macro dots(label, half, first) %}
{{ label }}:
    DEC LR11 1 ; BEQ LR11 CR1 {{ label }}_last ;;
{{ label }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR10 {{ cr.widths }}.{{ half }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.rowstep }} ; INC LR10 1 ; DEC LR11 1 ; BNE LR11 CR1 {{ label }}_loop ;;
{{ label }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR10 {{ cr.widths }}.{{ half }} ; INC LR10 1 ; B chunk_done ;;
{% endmacro %}
{{ dots('first_full', 'L', true) }}
{{ dots('more_full', 'L', false) }}
{{ dots('first_tail', 'H', true) }}
{{ dots('more_tail', 'H', false) }}
chunk_done:
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.blocks }} chunk ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR3 LR3 {{ cr.rowstep }} ; SET LR2 CR1 ; INC LR13 1 ; BLT.S LR13 {{ cr.n }} column ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 128 ;;
    ADD LR4 LR4 {{ cr.tilestep }} ; B tile ;;
