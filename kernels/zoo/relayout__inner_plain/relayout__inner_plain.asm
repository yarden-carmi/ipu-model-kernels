{# Gather each channel's pixel directly into the output channel row. #}
{% macro gather(label, count, mask, size) %}
{% if size == 1 %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_stride }} ; INC LR8 1 ;;
{% if size % 2 == 0 %}
    ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_stride }} ; INC LR8 1 ;;
{% endif %}
    ADDBI LRD6 1 ; BLT.S LR8 {{ count }} {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ; DEC LR2 1 ;;
channel:
    SET LR11 CR0 ; SET LR14 LR15 ;;
batch:
    SET LR1 LR14 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
pixel:
    SET LR3 LR1 ; SET LR12 CR0 ;;
{% if in0_d2 // 128 %}
channel_chunk:
    {{ gather('full_channel', cr.lanes, cr.active, 128) }}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.full_chunks }} channel_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_channel', cr.channels_limit, cr.tail_channels, in0_d2 % 128) }}
{% endif %}
    INC LR9 1 ; INC LR13 1 ; ADDBI LRD4 1 ;;
    BGE.S LR9 {{ cr.width }} next_batch ;;
    BLT.S LR13 {{ cr.lanes }} pixel ;;
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 1 ; B pixel ;;
next_batch:
    ADD LR14 LR14 {{ cr.plane }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches_limit }} batch ;;
{% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
advance_chunk:
    SET LR8 CR0 ;;
advance_full:
    ADD LR15 LR15 {{ cr.width_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.lanes }} advance_full ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.full_chunks }} advance_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR8 CR0 ;;
advance_tail:
    ADD LR15 LR15 {{ cr.width_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.channels_limit }} advance_tail ;;
{% endif %}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.height }} channel ;;
    HALT ;;
