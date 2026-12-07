{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
{% macro tilebody(tag, unrolled=false, last=false) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR8 CR0 ; INC LR7 1 ;;
    INC LR8 128 ;;
    BNE LR7 {{ cr.oc }} gather_{{ tag }} ;;
    SET LR8 LR15 ;;
gather_{{ tag }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR8 CR1 singleton_{{ tag }} ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR8 LR6 finish_{{ tag }} ;;
next_{{ tag }}:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR8 next_{{ tag }} ;;
finish_{{ tag }}:
    {{ scatter(advance=true) }} ; B gathered_{{ tag }} ;;
singleton_{{ tag }}:
    {{ scatter() }} ;;
gathered_{{ tag }}:
    ADD LR4 LR4 {{ cr.ic }} ;
    {% if not unrolled %}BEQ LR7 {{ cr.oc }} tail_store ;;
    {{ store(full) }}
    B tile ;;
tail_store:
    {{ store(tail) }}
    {% elif last %};;
    {{ store(tail) }}
    {% else %};;
    {{ store(full) }}
    {% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
column:
    SET LR4 LR10 ; SET LR7 CR0 ;;
tile:
    {% if 128 < out0_d2 <= 256 %}
    {% for i in range(2) %}{{ tilebody(i, true, i == 1) }}{% endfor %}
    {% else %}
    {{ tilebody('general') }}
    {% endif %}
    ADD LR3 LR3 LR5 ;;
    SUB LR3 LR3 {{ cr.oc }} ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.out0_d3 }} column ;;
    SET LR6 CR1 ;;
rewind:
    SUB LR3 LR3 LR5 ; INC LR6 1 ; BLT.S LR6 {{ cr.out0_d3 }} rewind ;;
    ADD LR3 LR3 {{ cr.oc }} ;;
    ADD LR1 LR1 LR9 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
