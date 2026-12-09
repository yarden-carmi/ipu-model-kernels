{% macro dot_block(looping=false) %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.coeff }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full_ds }}.L ; LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full_ds }}.L ; INC LR9 1 ; INC LR5 1{% if looping %} ; INC LR6 1 ; BLT.S LR6 {{ cr.block_last }} block{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR15 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR9 LR10 ; SET LR12 CR0 ;;
row:
    SET LR13 CR0 ;;
chunk:
    SET LR14 CR0 ;;
pixel:
    SET LR5 LR8 ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.full_ds }}.L ; INC LR5 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
    {{ dot_block() }}
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
block:
    {{ dot_block(true) }}
{% endif %}
    INC LR14 1 ; INC LR13 1 ; BLT.S LR14 LR7 more_pixel ;;
store:
{% if in0_d3 > 128 %}
    BLT.S LR13 LR4 store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% if in0_d3 > 128 %}
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
{% endif %}
    INC LR3 1 ;;
    BLT.S LR13 {{ cr.width }} chunk ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.height }} row ;;
    ADD LR8 LR8 {{ cr.coeff_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.channels }} channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
more_pixel:
    BLT.S LR13 LR4 pixel ;;
    B store ;;
