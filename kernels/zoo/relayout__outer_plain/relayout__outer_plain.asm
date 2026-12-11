{# Gather a channel from consecutive spatial rows, packing eight height items. #}
{% macro gather(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_chunks }} ;;
    {% if count == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_chunks }} ; SET LR9 CR0 ;;
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.gather_limit }} gather_{{ tag }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% else %}
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - block * 32] | min) %}
    {% set pos = block * 32 + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_chunks }}{% else %} ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
{% endmacro %}
{% macro full_group(tag) %}
    {% if (8 * in0_d3) // 128 > 1 %}
    SET LR8 CR0 ;;
    {% endif %}
    {% if (8 * in0_d3) // 128 %}
full_row_{{ tag }}:
    {{ gather(128, cr.active, 'full_' ~ tag) }}
    {% if (8 * in0_d3) // 128 > 1 %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.full_row_count }} full_row_{{ tag }} ;;
    {% endif %}
    {% endif %}
    {% if (8 * in0_d3) % 128 %}
    {{ gather((8 * in0_d3) % 128, cr.full_group_tail, 'full_tail_' ~ tag) }}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR15 LR11 ;;
channel:
    SUB LR3 LR15 {{ cr.source_chunks }} ; SET LR10 CR0 ;;
{% if in0_d2 // 8 %}
{% if in0_d2 // 8 == 2 %}
    {% for g in range(2) %}{{ full_group(g) }}{% endfor %}
{% else %}
group:
    {{ full_group('loop') }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.full_group_count }} group ;;
{% endif %}
{% endif %}
{% if in0_d2 % 8 %}
    SET LR8 CR0 ;;
    {% if ((in0_d2 % 8) * in0_d3) // 128 %}
last_row:
    {{ gather(128, cr.active, 'last') }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.last_row_count }} last_row ;;
    {% endif %}
    {% if ((in0_d2 % 8) * in0_d3) % 128 %}
    {{ gather(((in0_d2 % 8) * in0_d3) % 128, cr.last_group_tail, 'last_tail') }}
    {% endif %}
    ADD LR2 LR2 {{ cr.skip_rows }} ;;
{% endif %}
    INC LR12 1 ; INC LR14 1 ; ADDBI LRD4 1 ;;
    {% if in0_d1 > 128 %}
    SET LR1 {{ cr.gather_limit }} ;;
    INC LR1 3 ;;
    BLT.S LR14 LR1 channel_same ;;
    SET LR14 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR15 1 ;;
channel_same:
    {% endif %}
    {% if in0_d1 > 1 %}SET LR1 CR1 ;;
    {% for x in range((in0_d1 - 1 + 254) // 255) %}INC LR1 {{ [255, in0_d1 - 1 - 255*x] | min }} ;;{% endfor %}
    BLT.S LR12 LR1 channel ;;{% endif %}
    ADD LR11 LR11 {{ cr.source_batch }} ; INC LR13 1 ;;
    {% if in0_d0 > 1 %}SET LR1 CR1 ;;
    {% for x in range((in0_d0 - 1 + 254) // 255) %}INC LR1 {{ [255, in0_d0 - 1 - 255*x] | min }} ;;{% endfor %}
    BLT.S LR13 LR1 batch ;;{% endif %}
    HALT ;;
