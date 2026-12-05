{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    DEC LR0 1 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST') }}
    {{ product(cr.fp_base, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ; SET LR7 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR9 LR6 ;;
channel:
    SET LR10 CR0 ; SET LR2 LR9 ;;
width:
    SET LR3 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.chunks }} CR1 last ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR13 chunk ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR10 1 ; INC LR2 1 ; INC LR1 1 ;;
    ADD LR2 LR2 {{ cr.stride }} ;;
    SUB LR2 LR2 {{ cr.chunks }} ;;
    BLT.S LR10 {{ cr.in0_d3 }} width ;;
    ADD LR9 LR9 {{ cr.chunks }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d1 }} channel ;;
    ADD LR6 LR6 LR14 ; INC LR7 1 ;;
    BLT.S LR7 LR15 batch ;;
    HALT ;;
