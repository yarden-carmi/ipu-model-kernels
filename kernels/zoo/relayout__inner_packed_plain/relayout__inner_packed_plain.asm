{% macro pixel_segment(slot, seg, start, count, tag) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if start %}ADDBI LRD4 {{ start }} ;;{% endif %}
    SET LR3 CR0 ;;
    INC LR3 {{ count - 1 }} ;;
pixel_{{ tag }}_{{ slot }}_{{ seg }}:
    SET LR2 LR11 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if seg %}INC LR2 {{ seg }} ;;{% endif %}
    {% for chunk in range((in0_d1 + 127) // 128) %}
    {% set n = [128, in0_d1 - chunk * 128]|min %}
    SET LR8 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    {% if n > 2 %}INC LR14 {{ n - 3 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADD LR2 LR2 {{ cr.stride_new }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if n > 2 %}
channel_{{ tag }}_{{ slot }}_{{ seg }}_{{ chunk }}:
    {% if in0_d3 == 128 and n == 64 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.stride_new }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.channel_replicated }} channel_{{ tag }}_{{ slot }}_{{ seg }}_{{ chunk }} ;;
    {% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.stride_new }} ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR8 LR14 channel_{{ tag }}_{{ slot }}_{{ seg }}_{{ chunk }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.stride_new }} ;;
    {% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ACTIVATE.QUANTIZE identity {{ cr.tail_channels if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR2 LR2 {{ cr.stride_new }} ;;
    {% endif %}
    {% if n > 1 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    {% endif %}
    INC LR1 1 ;;
    {% endfor %}
    ADDBI LRD4 1 ; INC LR15 1 ; BLT.S LR15 LR3 pixel_{{ tag }}_{{ slot }}_{{ seg }} ;;
{% endmacro %}
{% macro group(n, tag) %}
{% for slot in range(n) %}
{% set first = slot * in0_d3 %}
{% set last = first + in0_d3 %}
{% for seg in range(first // 128, (last + 127) // 128) %}
{% set lo = [first, seg * 128]|max %}
{% set hi = [last, (seg + 1) * 128]|min %}
{{ pixel_segment(slot, seg, lo - seg * 128, hi - lo, tag) }}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
batch:
{% if in0_d2 > 4 %}
    SET LR13 CR0 ;;
groups:
    {{ group(4, 'normal') }}
    ADD LR11 LR11 {{ cr.group_rows_new }} ; INC LR13 1 ; BLT.S LR13 {{ cr.group_last_new }} groups ;;
{% endif %}
    {{ group((in0_d2 - 1) % 4 + 1, 'final') }}
    ADD LR11 LR11 {{ cr.batch_skip_new }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batch_last_new }} batch ;;
    HALT ;;
