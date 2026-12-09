{# The original chunk transpose, traversed in the opposite direction. #}
{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR2 LR3 ;;
    {% if in0_d1 != 1 %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;{% endif %}
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.channel_stride }} ;;
    {% if count > 2 %}
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.channel_stride }} ; ADDBI LRD6 1 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_stride }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR3 LR2 ;;
{% endmacro %}
{% macro pixel(tag) %}
    SET LR3 LR14 ; SET LR10 CR0 ;;
    {% if in0_d1 // 128 %}
channels_{{ tag }}:
    {{ chunk(128, cr.active, 'full_' ~ tag) }}
    INC LR10 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR10 {{ cr.full_channels }} channels_{{ tag }}{% endif %} ;;
    {% endif %}
    {% if in0_d1 % 128 %}{{ chunk(in0_d1 % 128, cr.tail_channels, 'tail_' ~ tag) }}{% endif %}
{% endmacro %}
{% macro segment(count, tag) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if count > 1 %}INC LR15 {{ count - 1 }} ;;{% endif %}
    {% if in0_d1 == 1 %}LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;{% endif %}
pixel_{{ tag }}:
    {{ pixel(tag) }}
    ADDBI LRD4 1 ; DEC LR15 1 {% if count > 1 %}; BGT.S LR15 CR0 pixel_{{ tag }}{% endif %} ;;
    INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; SET LR13 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR14 LR12 ;;
height:
    {% if in0_d3 // 128 %}
    SET LR9 CR0 ;;
width_chunks:
    {{ segment(128, 'full') }}
    INC LR9 1 {% if in0_d3 // 128 > 1 %}; BLT.S LR9 {{ cr.width_chunks }} width_chunks{% endif %} ;;
    {% endif %}
    {% if in0_d3 % 128 %}{{ segment(in0_d3 % 128, 'tail') }}{% endif %}
    INC LR11 1 {% if in0_d2 > 1 %}; BLT.S LR11 {{ cr.height_last }} height{% endif %} ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR13 1 {% if in0_d0 > 1 %}; BLT.S LR13 {{ cr.batch_last }} batch{% endif %} ;;
    HALT ;;
