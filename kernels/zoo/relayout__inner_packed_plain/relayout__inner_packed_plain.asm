{# Transpose each pixel from packed spatial lanes into channel lanes. #}
{% macro channels(n, bound, mask, label, full_chunk=false) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR1 ;;
    {# Read the current row while prefetching the next channel into the same slot. #}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ;;
    {% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ;;
    {% if n > 2 %}
channel_{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ; INC LR10 1 ; BLT.S LR10 {{ bound }} channel_{{ label }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if n > 1 %} ; ADDBI LRD6 1{% endif %}{% if full_chunk and in0_d1 // 128 > 1 %} ; INC LR14 1{% endif %} ;;
{% endmacro %}
{% macro segment(parity, start, count, tag) %}
    SET LR11 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR11 {{ count - 1 }} ;;
    ADDBI LRD4 {{ (parity * in0_d3 + start) % 128 }} ;;
pixel_{{ tag }}:
    SUB LR3 LR1 {{ cr.stride }} ; SET LR14 CR0 ;;
    {% if (parity * in0_d3 + start) // 128 %}INC LR3 {{ (parity * in0_d3 + start) // 128 }} ;;{% endif %}
    {% if in0_d1 // 128 %}
chunk_full_{{ tag }}:
    {{ channels(128, cr.full, cr.active, 'full_' ~ tag, true) }}
    {% if in0_d1 // 128 > 1 %}BLT.S LR14 {{ cr.full_chunks }} chunk_full_{{ tag }} ;;{% endif %}
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ channels(in0_d1 % 128, cr.tail_count, cr.tail_channels, 'tail_' ~ tag) }}
    {% endif %}
    ADDBI LRD4 1 ; DEC LR11 1 ; BNE LR11 CR0 pixel_{{ tag }} ;;
{% endmacro %}
{% macro row(parity, suffix) %}
    {% for b in range((in0_d3 + 127) // 128 + 1) %}
    {% set start = [0, b * 128 - parity * in0_d3] | max %}
    {% set end = [in0_d3, (b + 1) * 128 - parity * in0_d3] | min %}
    {% if end > start %}{{ segment(parity, start, end-start, suffix ~ '_' ~ b) }}{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ;;
    INC LR13 {{ in0_d0 - 1 }} ;;
batch:
    SET LR12 CR0 ;;
    INC LR12 {{ [0, in0_d2 // 2 - 1] | max }} ;;
    {% if in0_d2 // 2 %}
pair:
    {{ row(0, 'even') }}
    {{ row(1, 'odd') }}
    ADD LR1 LR1 {{ cr.group_rows }} ; DEC LR12 1 ; BNE LR12 CR0 pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}{{ row(0, 'last') }} ADD LR1 LR1 {{ cr.group_rows }} ;;{% endif %}
    ADD LR1 LR1 {{ cr.batch_skip }} ; DEC LR13 1 ; BNE LR13 CR0 batch ;;
    HALT ;;
