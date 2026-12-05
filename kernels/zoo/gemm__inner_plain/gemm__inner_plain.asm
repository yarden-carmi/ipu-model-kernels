{# Stream output-channel vectors, interleaving residuals for the first p
   weights in each input chunk. Other weights use one vector product. #}
{% macro load(slot, step=1) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 {{ step }}{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro pair(prefetch) %}
    {{ mac('LR0', 'LR3') }} ; INC LR3 1 ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'LR3') }}{% if prefetch %} ; {{ load('LR0') }} ; BLT.S LR3 LR11 {{ prefetch }}{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.more_rows }} ; DEC LR5 1 ; BEQ LR14 {{ cr.full_end }} precision_dispatch ;;
    SET LR12 CR0 ;;
row:
    SUB LR4 LR0 CR1 ; SET LR6 {{ cr.tiles }} ;;
tile:
    SUB LR2 LR8 CR1 ; SET LR9 {{ cr.chunks }} ; {{ load('LR0') }} ;;
    {{ mac('LR0', 'CR1', true) }} ; ADD LR4 LR4 LR12 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR7 {{ cr.full_end }} ;;
    BNE LR9 CR0 endpoints ;;
    SET LR7 {{ cr.end }} ;;
endpoints:
    SET LR11 LR14 ; SUB LR3 LR0 CR1 ; {{ load('LR0') }} ; BLT.S LR14 LR7 pairs ;;
    SUB LR11 LR7 CR1 ; BLT.S LR7 CR1 short_last ;;
short_pairs:
    {{ pair('short_pairs') }}
short_last:
    {{ pair(false) }}
    B finish ;;
pairs:
    {{ pair('pairs') }}
    DEC LR7 2 ;;
    BLT.S LR7 LR3 last ;;
    BNE LR12 CR0 raw_high_loop ;;
raw_loop:
    {{ mac('LR0', 'LR3') }} ; INC LR3 1 ; {{ load('LR0') }} ; BLT.S LR3 LR7 raw_loop ;;
    B last ;;
raw_high_loop:
    {# The long, same-format path skips every other packed row here. #}
    {{ mac('LR0', 'LR3') }} ; INC LR3 1 ; {{ load('LR0', 2) }} ; BLT.S LR3 LR7 raw_high_loop ;;
last:
    {{ mac('LR0', 'LR3') }} ; INC LR3 1 ; ADD LR4 LR4 LR12 ; BNE LR9 CR0 chunk ;;
finish:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;

{# Long reductions retain 78 pairs per chunk when the formats match;
   the differing output format uses all pairs. #}
precision_dispatch:
    SET LR11 {{ cr.qf_in0 }} ;;
    BNE LR11 {{ cr.qf_out0 }} precise_row ;;
    SET LR12 CR1 ; DEC LR14 50 ; B row ;;
precise_row:
    {# Refill R0 in the last residual word, after its scalar is consumed. #}
    SUB LR4 LR0 CR1 ; SET LR6 LR12 ;;
precise_tile:
    {{ load('LR0') }} ;;
precise_bias:
    {{ mac('LR0', 'CR1', true) }} ; {{ load('LR1') }} ; SET LR2 LR8 ; SET LR9 {{ cr.more_chunks }} ;;
    {{ mac('LR1', 'CR1') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
precise_chunk:
    {{ load('LR0') }} ; SET LR7 LR13 ; SET LR3 CR0 ; BNE LR9 CR0 precise_loop ;;
    SET LR7 LR15 ; BLT.S LR15 CR0 precise_last_lane ;;
precise_loop:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'LR11') }} ; {{ load('LR0') }} ; SET LR11 LR3 ; INC LR3 1 ; BLT.S LR3 LR7 precise_loop ;;
precise_last_lane:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ; BEQ LR9 CR0 precise_finish ;;
    {{ mac('LR1', 'LR3') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; B precise_chunk ;;
precise_finish:
    BEQ LR6 CR0 precise_last_tile ;;
    {{ mac('LR1', 'LR3') }} ; {{ store(cr.full) }} ; {{ load('LR0') }} ; DEC LR6 1 ; B precise_bias ;;
precise_last_tile:
    {{ mac('LR1', 'LR3') }} ; {{ store(cr.tail) }} ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR0 precise_row ;;
    HALT ;;
