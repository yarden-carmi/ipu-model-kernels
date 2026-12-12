{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
{% macro fast_tile(n) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR5 CR1 ;;
    ADDB LRD6 LR11 ; INC LR5 2 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ;;
    {{ scatter(prefetch=true) }} ;;
fast_gather_{{ n }}:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR5 1 ; BLT.S LR5 LR9 fast_gather_{{ n }} ;;
    {{ scatter(advance=true) }} ; ADD LR4 LR4 {{ cr.ic }} ;;
    {{ store(full) }}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    SET LR15 LR9 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
row:
    SET LR4 LR10 ; SET LR0 CR0 ;;
    INC LR0 2 ; BNE LR0 {{ cr.oc }} normal_row ;;
    BNE LR15 LR9 normal_row ;;
    {% for n in range(2) %}{{ fast_tile(n) }}{% endfor %}
    B row_done ;;
normal_row:
    SET LR0 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR5 CR1 ;;
    ADDB LRD6 LR11 ; SET LR8 LR9 ; INC LR0 1 ;;
    BNE LR0 {{ cr.oc }} gather ;;
    SET LR8 LR15 ;;
gather:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ; BEQ LR8 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR5 2 ;;
    BLT.S LR8 LR5 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR5 1 ; BLT.S LR5 LR8 gather_next ;;
finish_gather:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    ADD LR4 LR4 {{ cr.ic }} ; BEQ LR0 {{ cr.oc }} tail_store ;;
    {{ store(full) }}
    B tile ;;
tail_store:
    {{ store(tail) }}
row_done:
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.height }} row ;;
    ADD LR1 LR1 {{ cr.in_plane }} ;;
    BLT.S LR1 {{ cr.input_end }} plane ;;
    HALT ;;
