{% macro unrolled_row() %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ; SET LR8 CR0 ;;
    INC LR2 128 ; DEC LR8 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
channel:
    SET LR7 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ {{ cr.channel_rows }} CR0 last_row ;;
{% set nrows = ((in0_d2 + (128 // in0_d3 if in0_d3 <= 128 else 1) - 1) // (128 // in0_d3 if in0_d3 <= 128 else 1)) * ((in0_d3 * (128 // in0_d3 if in0_d3 <= 128 else 1) + 127) // 128) - 1 %}
{% if nrows <= 32 %}
{% for i in range(nrows) %}
    {{ unrolled_row() }}
{% endfor %}
{% else %}
row:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR8 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.channel_rows }} row ;;
{% endif %}
last_row:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR8 1 ;;
    INC LR4 1 ; INC LR6 1 ; BLT.S LR4 {{ cr.channels }} next_channel ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
next_channel:
    BLT.S LR6 LR2 channel ;;
    SET LR6 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BEQ CR0 CR0 channel ;;
