{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter() %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR7 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR3 CR0 ;
    SET LR0 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
batch:
    SET LR1 LR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
column:
    SET LR5 LR1 ; SET LR6 CR0 ;;
channel:
    SET LR4 LR5 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ scatter() }}
    ADDBI LRD12 1 ; INC.MODP2 LR15 CR1 7 ; BEQ LR7 {{ cr.height }} last ;;
    BNE LR15 CR0 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR5 LR5 {{ cr.channel_rows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR1 1 ;;
same_chunk:
    BLT.S LR2 LR8 column ;;
    ADD LR0 LR0 LR9 ;;
    BLT.S LR0 LR10 batch ;;
    HALT ;;
