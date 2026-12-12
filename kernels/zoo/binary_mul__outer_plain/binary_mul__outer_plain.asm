{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.column_step }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    SET LR14 CR0 ;;
    {# Synthesize 1/8 in the input format and broadcast it. #}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BNE LR8 CR1 packed_plane ;;
plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
row:
    SET LR4 LR10 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR8 LR9 ; INC LR7 1 ;;
    BNE LR7 LR5 gather ;;
    SET LR8 LR15 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR8 CR1 singleton ;;
    {# One lane from each input row becomes one lane of the output row. #}
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR8 LR6 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR8 gather_next ;;
finish_gather:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    ADD LR4 LR4 {{ cr.column_step }} ; BEQ LR7 LR5 tail_store ;;
    {{ store(full) }}
    B tile ;;
tail_store:
    {{ store(tail) }}
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.h }} row ;;
    ADD LR1 LR1 {{ cr.ic }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;

packed_plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
packed_group:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR7 CR0 ;;
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR4 LR10 ; SET LR6 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ scatter(prefetch=true) }} ; INC LR6 1 ; BEQ LR15 CR1 packed_row_done ;;
packed_columns:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR15 packed_columns ;;
packed_row_done:
    INC LR2 1 ; INC LR7 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 packed_same_chunk ;;
    INC LR10 1 ;;
packed_same_chunk:
    BEQ LR2 {{ cr.h }} packed_store ;;
    BEQ LR7 LR8 packed_store ;;
    SET LR4 LR10 ; SET LR6 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
packed_more:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR15 packed_more ;;
    B packed_row_done ;;
packed_store:
    {{ store(tail) }}
    BLT.S LR2 {{ cr.h }} packed_group ;;
    ADD LR1 LR1 {{ cr.ic }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} packed_plane ;;
    HALT ;;
