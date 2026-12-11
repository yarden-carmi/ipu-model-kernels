{# Gather each channel's spatial plane from the channel-lane source. #}
{% macro gather(count, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - block * 32] | min) %}
    {% set pos = block * 32 + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR11 CR0 ; DEC LR1 1 ;;
batch:
    SET LR12 LR11 ; SET LR9 CR0 ;;
height:
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR8 LR12 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SUB LR3 LR8 {{ cr.channel_chunks }} ; SET LR10 CR0 ;;
{% if in0_d3 // 128 %}
full_row:
    {{ gather(128, cr.active) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.spatial_chunks }} full_row ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ gather(in0_d3 % 128, cr.spatial_tail) }}
{% endif %}
    ADDBI LRD4 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.channels_limit }} channel_next ;;
    ADD LR12 LR12 {{ cr.row_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.height_last }} height ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches_limit }} batch ;;
    HALT ;;
channel_next:
    INC LR15 1 ; BLT.S LR15 {{ cr.wrap_limit }} same_chunk ;;
    SET LR15 CR0 ; ADDBI LRD4 -128 ; INC LR8 1 ;;
same_chunk:
    BLT.S CR0 {{ cr.wrap_limit }} channel ;;
