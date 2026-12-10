{# Gather one output row directly; each word consumes the previous load. #}
{% macro gather(count, mask, repeat=false) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 CR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR1 1 ;;
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - 32 * block] | min) %}
    {% set pos = 32 * block + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}
    {% if pos + 1 < count %}
      ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% else %}
      ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if repeat %} ; INC LR10 1 ; BLT.S LR10 {{ cr.full_width_count }} full_row{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR6 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR12 LR2 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SUB LR3 LR12 {{ cr.src_stride }} ; SET LR10 CR0 ;;
{% if in0_d2 // 128 %}
full_row:
    {{ gather(128, cr.active, true) }}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, cr.tail) }}
{% endif %}
    ADDBI LRD4 1 ; INC LR11 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.full }} same_chunk ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
same_chunk:
    BLT.S LR11 {{ cr.channels_limit }} channel ;;
    ADD LR2 LR2 {{ cr.out_skip }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batches_limit }} batch ;;
    HALT ;;
