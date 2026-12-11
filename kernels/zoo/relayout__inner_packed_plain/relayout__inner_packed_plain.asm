{# Gather one spatial position across channels into each output row. #}
{% macro gather(label, count, mask, size) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 1 ; SUB LR3 LR3 {{ cr.channel_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
{% if size > 1 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ count }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR11 CR0 ; SET LR14 LR15 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
height:
    SET LR9 CR0 ;;
pixel:
    SET LR3 LR14 ;;
{% if in0_d1 // 128 %}
    SET LR1 CR0 ;;
chunk:
    {{ gather('full_channel', cr.lanes, cr.active, 128) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather('tail_channel', cr.channels_limit, cr.tail_channels, in0_d1 % 128) }}
{% endif %}
    INC LR9 1 ; INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} no_wrap ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.width }} pixel ;;
    INC LR11 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.input_pack }} next_height ;;
    SET LR13 CR0 ;;
    BEQ LR12 CR0 next_height ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
next_height:
    BLT.S LR11 {{ cr.height }} height ;;
    ADD LR15 LR15 {{ cr.batch_stride }} ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
