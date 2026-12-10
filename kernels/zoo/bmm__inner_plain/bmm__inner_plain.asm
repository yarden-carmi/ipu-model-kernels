{# Dot products fill one output column, with matrix rows on the lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR4 {{ cr.n }} ;;
column:
    SET LR5 {{ cr.m }} ; SET LR6 LR0 ;;
tile:
    SET LR7 LR5 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLE.S LR7 LR9 tile_ready ;;
    SET LR7 LR9 ;;
tile_ready:
    SET LR10 LR6 ; SET LR11 LR1 ; SET LR12 {{ cr.chunks }} ;;
chunk:
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR8 ; SET LR13 LR10 ; SET LR14 LR7 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    BEQ LR12 {{ cr.chunks }} first_chunk ;;
    BEQ LR12 CR1 tail_loop ;;
    B full_loop ;;
    {% macro dots(label, half, first) %}
{{ label }}:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR15 {{ cr.widths }}.{{ half }} ; INC LR15 1 ; ADD LR13 LR13 {{ cr.chunks }} ; DEC LR14 1 ; BNE LR14 CR1 {{ label }} ;;
    {% endmacro %}
first_chunk:
    BEQ LR12 CR1 first_tail_loop ;;
    {{ dots('first_loop', 'L', true) }}
    B next_chunk ;;
    {{ dots('full_loop', 'L', false) }}
next_chunk:
    INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; B chunk ;;
    {{ dots('first_tail_loop', 'H', true) }}
    B store ;;
    {{ dots('tail_loop', 'H', false) }}
store:
    BNE LR5 LR7 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; SUB LR5 LR5 LR7 ; ADD LR6 LR13 CR0 ; BNE LR5 LR7 tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    ADD LR0 LR0 {{ cr.a_batch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
