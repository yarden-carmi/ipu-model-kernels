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
    SET LR5 CR0 ;;
channel:
    SET LR4 LR10 ; SET LR2 CR0 ;;
batch:
    SET LR1 LR4 ; SET LR9 CR0 ; BEQ {{ full }} {{ tail }} dense_setup ;;
row:
    SET LR11 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR11 1 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    BNE LR11 {{ cr.oc }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR11 {{ cr.oc }} chunk ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ lr.height }} row ;;
    B batch_end ;;
dense_setup:
    ADD LR9 LR4 {{ cr.channel_stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR9 1 ; DEC LR3 1 ;;
    BEQ LR1 LR9 dense_last ;;
    DEC LR9 1 ;;
dense_loop:
    MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; BLT.S LR1 LR9 dense_loop ;;
dense_last:
    MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR3 1 ;;
batch_end:
    ADD LR4 LR4 {{ lr.batch_stride }} ; INC LR2 1 ;;
    BLT.S LR2 {{ lr.in0_d0 }} batch ;;
    ADD LR10 LR10 {{ cr.channel_stride }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.channels }} channel ;;
    HALT ;;
