{# Each output lane comes from a distinct input row; the single accumulator cannot retain multiple output rows for reuse. #}
{% macro gather(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR1 1 ;;
    {% if count == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; SET LR10 CR0 ;;
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR10 1 ; BLT.S LR10 {{ cr.block_count }} gather_{{ tag }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.spatial_chunks }} full_row ;;
    {% else %}
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - block * 32] | min) %}
    {% set pos = block * 32 + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR13 CR0 ;;
batch:
    SET LR8 LR11 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SUB LR3 LR8 {{ cr.channel_chunks }} ; SET LR9 CR0 ;;
{% if in0_d2 // 128 %}
full_row:
    {{ gather(128, cr.active, 'full') }}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, cr.spatial_tail, 'tail') }}
{% endif %}
    ADDBI LRD4 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.channels_limit }} channel_next ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches_limit }} batch ;;
    HALT ;;
channel_next:
    INC LR15 1 ; BLT.S LR15 {{ cr.wrap_limit }} same_chunk ;;
    SET LR15 CR0 ; ADDBI LRD4 -128 ; INC LR8 1 ;;
same_chunk:
    B channel ;;
