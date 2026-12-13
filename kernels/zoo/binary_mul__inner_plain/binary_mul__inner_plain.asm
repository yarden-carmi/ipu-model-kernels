{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR6 LR7 ;;
channel:
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
width:
    ADD LR4 LR6 LR8 ; SET LR5 CR1 ;;
tile:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR9 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR5 1 ; INC.MODP2 LR15 CR1 7 ; BEQ LR5 {{ cr.dimensions }}.L last_tile ;;
    BEQ LR15 CR0 full_tile ;;
    ADDBI LRD10 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; B gather ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR1 1 ; INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 width_continue ;;
    INC LR8 1 ;;
width_continue:
    BLT.S LR1 {{ cr.dimensions }}.H width ;;
    ADD LR6 LR6 {{ cr.channel_stride }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    SET LR7 LR6 ; DEC LR0 1 ; BNE LR0 CR1 batch ;;
    HALT ;;
