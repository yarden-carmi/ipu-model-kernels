{% macro channels(tag, n, ds) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR14 CR0 ;;
    {% if n > 2 %}INC LR14 {{ n - 3 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if n > 2 %}
channel_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.stride }} ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR8 LR14 channel_{{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; {% if n > 1 %}ADDBI LRD6 1 ; {% endif %}ADD LR2 LR2 {{ cr.stride }} ; INC LR1 1 ;;
{% endmacro %}
{% macro pixels(tag, count) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR3 CR0 ;;
    {% if count > 1 %}INC LR3 {{ count - 1 }} ;;{% endif %}
pixel_{{ tag }}:
    SET LR2 LR11 ;;
    {% if in0_d1 >= 128 %}
    {% if in0_d1 // 128 <= 32 %}
    {% for chunk in range(in0_d1 // 128) %}
    {{ channels(tag ~ '_full_' ~ chunk, 128, cr.active) }}
    {% endfor %}
    {% else %}
    SET LR10 CR0 ;;
full_{{ tag }}:
    {{ channels(tag ~ '_full', 128, cr.active) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.full_limit }} full_{{ tag }} ;;
    {% endif %}
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ channels(tag ~ '_tail', in0_d1 % 128, cr.tail) }}
    {% endif %}
    ADDBI LRD4 1 ; INC LR15 1 ; BLT.S LR15 LR3 pixel_{{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; DEC LR1 1 ;;
batch:
    SET LR11 LR12 ;;
    {% if in0_d2 > 128 %}
    SET LR9 CR0 ;;
segments:
    {{ pixels('full', 128) }}
    INC LR11 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.pixel_segments }} segments ;;
    {% endif %}
    {{ pixels('last', (in0_d2 - 1) % 128 + 1) }}
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.plane_limit }} batch ;;
    HALT ;;
