{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 LR5 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
scalar_ready:
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR3 CR0 ; SET LR0 CR0 ;;
column:
    SET LR2 CR0 ;;
chunk:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; BEQ LR2 LR5 last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR1 1 ;;
    BLT.S LR1 LR10 column ;;
    HALT ;;
