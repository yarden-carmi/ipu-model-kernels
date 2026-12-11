{# Gather one value per source channel into an output row. #}
{% macro gather(count, mask, tag) %}
    SET LR7 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.source_plane }} ;;
    {% if count == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.source_plane }} ; SET LR9 CR0 ; INC LR2 1 ;;
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.source_plane }} ; INC LR9 1 ; BLT.S LR9 {{ cr.gather_limit }} gather_{{ tag }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% else %}
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - block * 32] | min) %}
    {% set pos = block * 32 + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% else %} ; INC LR2 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.source_plane }}{% else %} ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    {% if in0_d2 > 128 %}SET LR1 CR0 ; INC LR1 128 ;;{% endif %}
height:
    ADD LR3 LR11 LR12 ; SET LR13 CR0 ;;
width:
    SUB LR10 LR3 {{ cr.source_plane }} ;;
    {% if in0_d1 // 128 %}
    SET LR8 CR0 ;;
channels:
    {{ gather(128, cr.active, 'full') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.full_group_count }} channels ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ gather(in0_d1 % 128, cr.tail_channels, 'tail') }}
    {% endif %}
    ADD LR3 LR3 {{ cr.source_chunks }} ; INC LR13 1 ; BLT.S LR13 {{ cr.width_limit }} width ;;
    INC LR14 1 ; ADDBI LRD4 1 ;;
    {% if in0_d2 > 128 %}
    BNE LR14 LR1 height_same ;;
    INC LR12 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ;;
height_same:
    {% endif %}
    BLT.S LR14 {{ cr.height_limit }} height ;;
    ADD LR11 LR11 {{ cr.source_batch }} ; INC LR15 1 ; BLT.S LR15 {{ cr.batches_limit }} batch ;;
    HALT ;;
