{# Scatter source elements into each packed destination row. #}
{% macro segment(n, src, dst, offset, label) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if src %}ADDBI LRD4 {{ src }} ;;{% endif %}
    {% if dst %}ADDBI LRD6 {{ dst }} ;;{% endif %}
    INC LR9 {{ n }} ; SET LR3 LR12 ;;
    {% if offset %}INC LR3 {{ offset }} ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
seg_{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; BLT.S LR8 LR9 seg_{{ label }} ;;
{% endmacro %}
{% macro group_body(parts, tag) %}
    {% set width = in0_d3 %}
    {% for chunk in range((parts * width + 127) // 128) %}
      {% for part in range(parts) %}
        {% set start = [chunk * 128, part * width] | max %}
        {% set end = [(chunk + 1) * 128, (part + 1) * width] | min %}
        {% if end > start %}
          {% set ns = namespace(pos=start) %}
          {% for piece in range(2) %}
            {% if ns.pos < end %}
              {% set src = (ns.pos - part * width) % 128 %}
              {% set count = [end - ns.pos, 128 - src] | min %}
              {{ segment(count, src, ns.pos - chunk * 128, part * ((width + 127) // 128) + (ns.pos - part * width) // 128, tag ~ '_' ~ chunk ~ '_' ~ part ~ '_' ~ piece) }}
              {% set ns.pos = ns.pos + count %}
            {% endif %}
          {% endfor %}
        {% endif %}
      {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.final_mask if parts == 1 else cr.regular_mask) if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    {% for p in range(parts) %}ADD LR12 LR12 {{ cr.height_stride }} ;;{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
channel:
    SET LR15 LR14 ; SET LR11 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR2 LR15 ;;
    DEC LR2 1 ;;
    {% if in0_d2 // 2 %}
group:
    {{ group_body(2, 'pair') }}
    INC LR10 1 ; BLT.S LR10 {{ cr.pair_count_new }} group ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ group_body(1, 'odd') }}
    {% for i in range((2 * in0_d3 + 127) // 128 - (in0_d3 + 127) // 128) %}INC LR2 1 ;;{% endfor %}
    {% endif %}
    ADD LR15 LR15 {{ cr.input_batch }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches_limit }} batch ;;
    ADD LR14 LR14 {{ cr.stride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.channels_limit }} channel ;;
    HALT ;;
