{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;; INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR7 ;;
    SET LR6 CR0 ;;
gather:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;; ADDB LRD10 LR8 ; ADDB LRD12 LR6 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; INC LR4 1 ; INC LR6 1 ; ADD LR5 LR5 {{ cr.channel_stride }} ;;
    BLT.S LR4 LR15 channel_ok ;;
    SET LR4 CR0 ; INC LR3 1 ; ADD LR7 LR7 {{ cr.ic }} ;;
    SET LR5 LR7 ;;
channel_ok:
    BEQ LR3 {{ cr.height }} last_store ;;
    SET LR10 CR0 ;; INC LR10 128 ;;
    BLT.S LR6 LR10 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;; INC LR0 1 ; SET LR6 CR0 ;;
    B gather ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;; INC LR0 1 ;;
    SUB LR7 LR7 {{ cr.channel_stride }} ; INC LR2 1 ; INC LR8 1 ;;
    SET LR10 CR0 ;; INC LR10 128 ;;
    BNE LR8 LR10 no_wrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
no_wrap:
    BLT.S LR2 {{ cr.width }} column ;;
    SET LR4 CR0 ;;
advance_batch:
    ADD LR1 LR1 {{ cr.channel_stride }} ; INC LR4 1 ;; BLT.S LR4 LR15 advance_batch ;;
    DEC LR9 1 ;; BNE LR9 CR0 batch ;;
    HALT ;;
