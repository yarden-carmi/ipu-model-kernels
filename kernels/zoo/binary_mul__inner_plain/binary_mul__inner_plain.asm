{% set full = cr.ds_full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
{% if const %}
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
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
{% else %}
    LD.MULT.CYCLIC LR14 {{ cr.fp_lo }} LR14 ;;
{% endif %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
batch_loop:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
column_loop:
    SET LR2 CR0 ; SET LR3 LR0 ;;
    ADD LR3 LR3 LR4 ;;
channel_loop:
    SET LR11 CR0 ;;
height_loop:
    {{ product('CR0', 'ADD.FIRST') }}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
gather:
    MULT.RC.VE LR14 LR5 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR3 LR3 {{ lr.chunks }} ; INC LR11 1 ;;
    BEQ LR11 {{ cr.height }} store_row ;;
    SET LR12 LR11 ;;
    INC.MODP2 LR12 CR0 7 ;;
    BEQ LR12 CR0 store_row ;;
    SET LR7 LR12 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDB LRD12 LR7 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B gather ;;
store_row:
    BEQ LR11 {{ cr.height }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR1 1 ;;
    BLT.S LR11 {{ cr.height }} height_loop ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel_loop ;;
    INC LR5 1 ; INC LR15 1 ;;
    BNE LR5 {{ cr.lanes }} next_column ;;
    SET LR5 CR0 ; INC LR4 1 ;;
next_column:
    BLT.S LR15 {{ cr.width }} column_loop ;;
    ADD LR0 LR0 {{ lr.batch_rows }} ; DEC {{ lr.batch }} 1 ;;
    BNE {{ lr.batch }} CR0 batch_loop ;;
    HALT ;;
