{# Each source row supplies exactly one element of the current output row. #}
{% macro gather(count, limit, label, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if in0_d1 == 1 %}
    ADDB LRD4 LR11 ;;
    BNE LR11 CR0 cached_{{ label }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
cached_{{ label }}:
{% else %}
    ADDB LRD4 LR11 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR8 1 ;;
{% if count > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR8 1 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR14 CR0 ; SET LR11 CR0 ; SET LR12 LR1 ;;
channel:
    SET LR3 LR12 {% if in0_d1 // 128 > 32 %}; SET LR9 CR0{% endif %} ;;
{% if in0_d1 // 128 %}
{% if in0_d1 // 128 <= 32 %}
    {% for i in range(in0_d1 // 128) %}
    {{ gather(128, cr.full_limit, 'full_pixel_' ~ i, cr.active) }}
    {% endfor %}
{% else %}
full_row:
    {{ gather(128, cr.full_limit, 'full_pixel', cr.active) }}
    INC LR9 1 ;;
    BLT.S LR9 {{ lr.full_count }} full_row ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather(in0_d1 % 128, lr.tail_limit, 'tail_pixel', cr.pixel_tail) }}
{% endif %}
    INC LR14 1 ; INC LR11 1 ;;
    BGE.S LR14 {{ cr.channels_limit }} next_batch ;;
    BLT.S LR11 {{ cr.lanes }} channel ;;
    SET LR11 CR0 ; INC LR12 1 ; B channel ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches_limit }} batch ;;
    HALT ;;
