{% macro slot(s, x) %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR8 LR2 ;;
    {% set off = (s * in0_d3 + x) % 128 - (x % 128) %}
    {% if off %}ADDBI LRD4 {{ off }} ;;{% endif %}
    {% set row = (s * in0_d3 + x) // 128 %}
    {% if row %}INC LR8 {{ row }} ;;{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 {% if s > 0 %}; ADDBI LRD6 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endmacro %}
{% macro group(n, x) %}
{% for s in range(n) %}{{ slot(s,x) }}{% endfor %}
    ADDBI LRD6 1 ;;
{% endmacro %}
{% macro segment(x, end, tag) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    {% if x % 128 %}ADDBI LRD12 {{ x % 128 }} ;;{% endif %}
    {% if end-x > 1 %}INC LR9 {{ end-x-1 }} ;;{% endif %}
seg_{{ tag }}:
    SET LR2 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% for chunk in range((in0_d2 + 127)//128) %}
    {% set count = [128, in0_d2 - chunk*128]|min %}
    {% set full = count // 8 %}
    {% if full > 0 %}
    SET LR14 CR0 ;;
group_{{ tag }}_{{ chunk }}:
    {{ group(8,x) }}
    ADD LR2 LR2 {{ cr.group_rows }} ; INC LR14 1 {% if full > 1 %}; BLT.S LR14 {{ cr.group_limit8 }} group_{{ tag }}_{{ chunk }}{% endif %} ;;
    {% endif %}
    {% if count % 8 %}{{ group(count % 8,x) }}{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {% endfor %}
    ADDBI LRD12 1 ; DEC LR9 1 {% if end-x > 1 %}; BGT.S LR9 CR0 seg_{{ tag }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR10 CR0 ; DEC LR1 1 ;;
channel:
    SET LR3 LR11 ; SET LR15 CR0 ;;
batch:
{% set ns = namespace(points=[0]) %}
{% for x in range(1,in0_d3) %}
{% for s in range(8) %}
{% if (s*in0_d3+x) % 128 == 0 and x not in ns.points %}{% set ns.points = ns.points + [x] %}{% endif %}
{% endfor %}
{% endfor %}
{% set ns.points = ns.points + [in0_d3] %}
{% for i in range(ns.points|length-1) %}{{ segment(ns.points[i], ns.points[i+1], i) }}{% endfor %}
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.batches }} batch ;;
    ADD LR11 LR11 {{ cr.plane }} ; INC LR10 1 ; BLT.S LR10 {{ cr.channels }} channel ;;
    HALT ;;
