{# Gather each width row from channel-lane input, one spatial position per word. #}
{% macro gather(tag, count, mask) %}
{% if in0_d3 == 1 %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
gather_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 {{ count }} gather_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR1 {{ cr.batch_stride }} ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    DEC LR2 1 ;;
batch:
    SET LR11 CR0 ; SET LR15 LR12 ; SET LR14 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR10 CR0 ;;
height:
    SET LR3 LR15 ;;
    {% if in0_d3 // 128 %}
    SET LR8 CR0 ;;
width_full:
    {{ gather('full', 'LR13', cr.active) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.width_full }} width_full ;;
    {% endif %}
    {% if in0_d3 % 128 %}
    {{ gather('tail', cr.width_tail_count, cr.width_tail) }}
    {% endif %}
    ADD LR15 LR15 {{ cr.row_step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.height }} height ;;
    SUB LR15 LR15 LR1 ; INC LR11 1 ; INC LR14 1 ;;
    ADDBI LRD4 1 ; BLT.S LR14 LR13 channel_next ;;
    SET LR14 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR15 1 ;;
channel_next:
    BLT.S LR11 {{ cr.channels_limit }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ;;
    BLT.S LR12 {{ cr.batch_end }} batch ;;
    HALT ;;
