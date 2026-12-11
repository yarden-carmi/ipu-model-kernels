{# Traverse output in N,H,C order; input channels are separated by a plane. #}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    DEC LR2 1 ;;
batch:
    SET LR6 CR0 ; SET LR8 LR9 ;;
height:
    SET LR3 CR0 ; SET LR10 LR8 ;;
{% if (in0_d3 + 127) // 128 == 1 %}
    SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d1 > 1 %}
channel_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.channels_before_last }} channel_fast ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
channel:
    SET LR1 LR10 ;;
    DEC LR1 1 ;;
{% if (in0_d3 + 127) // 128 <= 32 %}
{% for b in range((in0_d3 + 127) // 128) %}
    {{ row(cr.out_tail if loop.last else cr.out_full) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
blocks:
    {{ row(cr.out_full) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.blocks_end }} blocks ;;
    {{ row(cr.out_tail) }}
{% endif %}
    ADD LR10 LR10 {{ cr.stride }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channels_end }} channel ;;
{% endif %}
    ADD LR8 LR8 {{ cr.chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.height_end }} height ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.batch_end }} batch ;;
    HALT ;;
