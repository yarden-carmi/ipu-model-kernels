{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    SET LR2 CR1 ; BEQ {{ cr.chunks }} CR1 stream_setup ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 last_chunk ;;
chunk:
    {{ row(full) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
last_chunk:
    {{ row(tail) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
stream_setup:
    SET LR2 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR14 ; BEQ {{ cr.groups }} CR1 stream_single ;;
    DEC LR1 1 ;;
stream:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR14 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} stream ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
stream_single:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
