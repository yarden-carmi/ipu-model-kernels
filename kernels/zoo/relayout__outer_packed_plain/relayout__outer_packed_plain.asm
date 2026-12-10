{# Each destination lane comes from a different source row, so reshape must gather one lane per load. #}
{% macro gather(count, mask, repeat=false) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 CR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR1 1 ;;
    {% if count == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; SET LR8 CR0 ;;
gather_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.block_count }} gather_loop ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if repeat %} ; INC LR10 1 ; BLT.S LR10 {{ cr.full_width_count }} full_row{% endif %} ;;
    {% else %}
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
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR6 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR14 ;;
channel:
    SUB LR3 LR12 {{ cr.src_stride }} ; SET LR10 CR0 ;;
{% if in0_d2 // 128 %}
full_row:
    {{ gather(128, cr.active, true) }}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, cr.tail) }}
{% endif %}
    ADDBI LRD4 {{ in0_d0 }} ; INC LR11 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.full }} same_chunk ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR14 ;;
    ADD LR12 LR12 {{ cr.out_skip }} ;;
same_chunk:
    BLT.S LR11 {{ cr.channels_limit }} channel ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.batches_limit }} batch ;;
    HALT ;;
