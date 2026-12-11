{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false, loop=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
    {% if loop %}; INC LR10 1 ; BLT.S LR10 LR0 gather_next{% endif %} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    BEQ LR4 CR0 scalar_ready ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
scalar_ready:
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
batch:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
column:
    SET LR5 CR0 ; SET LR7 LR10 ;;
channel:
    SET LR4 LR7 ; SET LR6 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; INC LR6 1 ;;
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR0 CR0 ;;
    INC LR0 128 ; BNE LR6 {{ cr.oc }} gather ;;
    SET LR0 LR15 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR10 CR1 ; BEQ LR0 CR1 singleton ;;
    {{ scatter(prefetch=true) }}
    INC LR10 2 ; BLT.S LR0 LR10 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true, loop=true) }}
finish_gather:
    {{ scatter(advance=true) }}
    B gathered ;;
singleton:
    {{ scatter() }}
gathered:
    ADD LR4 LR4 {{ cr.ic }} ; BEQ LR6 {{ cr.oc }} tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BEQ LR3 LR9 done ;;
    ADD LR7 LR7 LR8 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.channels }} channel ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ; ADD LR10 LR1 CR0 ;;
    BEQ LR2 {{ cr.width }} batch_end ;;
    BNE LR11 CR0 column_base ;;
    INC LR1 1 ;;
column_base:
    SET LR10 LR1 ; B column ;;
batch_end:
    SUB LR1 LR7 {{ cr.ic }} ;;
    INC LR1 1 ;;
    B batch ;;
done:
    HALT ;;
