{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro coefficient(value, acc) %}
    MULT.VE LR0 {{ value }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR10 1 ;;
    LD.LUT 0 CR0 LR10 ; INC LR10 1 ;;
    LD.LUT 1 CR0 LR10 ; INC LR10 1 ;;
    LD.LUT 2 CR0 LR10 ; INC LR10 1 ;;
    LD.LUT 3 CR0 LR10 ; INC LR10 1 ;;
    LD.LUT 4 CR0 LR10 ; INC LR10 1 ;;
    {{ coefficient('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    DEC LR2 1 ;;
    {{ coefficient(cr.fp_hi, 'ADD.FIRST') }}
    {{ coefficient(cr.fp_lo, 'SUB') }}
    {{ coefficient(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 2 ;;
channel:
    SET LR6 CR0 ; SET LR7 LR3 ;;
batch:
    SET LR8 CR0 ; SET LR1 LR7 ;;
    DEC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    BGE.S LR8 {{ cr.half_rows }} last_row ;;
row:
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR9 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 LR11 row ;;
last_row:
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR9 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ADD LR7 LR7 {{ cr.batch_stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_last }} batch ;;
    ADD LR3 LR3 {{ cr.in0_d2 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.channel_last }} channel ;;
    HALT ;;
