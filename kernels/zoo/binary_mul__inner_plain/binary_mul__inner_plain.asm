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
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR11 CR0 ; SET LR1 LR10 ;;
column:
    SET LR5 CR0 ; SET LR6 LR1 ;;
channel:
    SET LR7 CR0 ; SET LR4 LR6 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; INC LR7 1 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR0 {{ lr.last }} ;;
    B gather_loop ;;
gather:
    INC LR0 128 ;;
gather_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; DEC LR0 1 ; BEQ LR0 CR1 gathered ;;
    ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR0 CR1 gather_last ;;
    DEC LR0 1 ;;
gather_next:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR0 1 ; BNE LR0 CR1 gather_next ;;
gather_last:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ;;
gathered:
    ADD LR4 LR4 {{ cr.ic }} ;;
    BNE LR7 {{ cr.oc }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B stored ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; BLT.S LR7 {{ cr.oc }} tile ;;
    ADD LR6 LR6 {{ cr.channel_stride }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.channels }} channel ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 column_continue ;;
    INC LR1 1 ;;
column_continue:
    BLT.S LR2 {{ lr.height }} column ;;
    SET LR10 LR6 ;;
    BLT.S LR10 {{ lr.batches }} batch ;;
    HALT ;;
