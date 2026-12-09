{# Gather each packed output row directly from the producer's rows. #}
{% macro row(n, tag, mask) %}
{% if n > 0 %}
    SET LR2 LR10 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR4 {{ [0, n - 2]|max }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for b in range(in0_d0) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if not loop.last %}ADDBI LRD8 1 ;;{% endif %}
{% endfor %}
{% if n > 1 %}
gather_{{ tag }}:
{% for b in range(in0_d0) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if loop.last %}; ADDBI LRD8 1 ; INC LR3 1 ; BLT.S LR3 LR4 gather_{{ tag }}{% endif %} ;;
    {% if not loop.last %}ADDBI LRD8 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if n > 0 %}; SET LR10 LR2{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR10 LR12 ; SET LR13 CR0 ;;
{% if in0_d1 >= 64 %}
group:
{% for r in range((in0_d0 * 64 + 127) // 128) %}
    {{ row([64 - r * (128 // in0_d0), 128 // in0_d0]|min, 'full' ~ r, cr.full_mask) }}
{% endfor %}
    INC LR13 1 ; BLT.S LR13 {{ cr.group_count }} group ;;
{% endif %}
{% if in0_d1 % 64 %}
{% for r in range((in0_d0 * 64 + 127) // 128) %}
    {% set n = [0, [(in0_d1 % 64) - r * (128 // in0_d0), 128 // in0_d0]|min]|max %}
    {{ row(n, 'tail' ~ r, cr.first_tail if r == 0 else cr.tail) }}
{% endfor %}
{% endif %}
    SET LR4 CR0 ;;
    INC LR4 127 ;;
    ADDBI LRD6 1 ; INC LR11 1 ; BLT.S LR11 LR4 next_channel ;;
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR12 1 ;;
next_channel:
    INC LR14 1 ; BLT.S LR14 {{ cr.channel_limit }} channel ;;
    HALT ;;
