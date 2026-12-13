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
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    DEC LR3 1 ;;
channel:
    SET LR6 LR7 ; SET LR8 CR0 ;;
batch:
{% if out0_d3 % 128 == 0 %}
    SET LR4 LR6 ; SET LR1 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BEQ {{ cr.channel_stride }} CR1 stream_last ;;
stream:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; INC LR1 1 ; BLT.S LR1 LR9 stream ;;
stream_last:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% else %}
    SET LR4 LR6 ; SET LR1 CR0 ;;
height:
    SET LR5 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
chunk:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; BEQ LR5 {{ cr.dimensions }}.H last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; INC LR5 1 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; INC LR3 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.dimensions }}.L height ;;
{% endif %}
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR8 1 ;;
    BLT.S LR8 LR0 batch ;;
    ADD LR7 LR7 {{ cr.channel_stride }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
