{# Scatter consecutive source segments into each packed output row. #}
{% macro item(pos, count) %}
    SET LR3 LR1 ; SET LR4 {% if count == 1 %}CR0{% else %}{{ cr.idx_lo }}{% endif %} ; SET LR5 {% if count == 1 %}CR0{% else %}{{ cr.idx_hi }}{% endif %} ;;
    INC LR3 {{ (pos // in0_d3) * ((in0_d3 + 127) // 128) + (pos % in0_d3) // 128 }} ; SET LR6 {% if count == 1 %}CR0{% else %}{{ cr.idx_lo }}{% endif %} ; SET LR7 {% if count == 1 %}CR0{% else %}{{ cr.idx_hi }}{% endif %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADDBI LRD4 {{ (pos % in0_d3) % 128 }} ; ADDBI LRD6 {{ pos % 128 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-count }} ;;
{% endmacro %}
{% macro group(n) %}
    {% for r in range(((4 * in0_d3 + 255) // 256) * 2) %}
    {% for block in range(4) %}
    {% for k in range(32) %}
    {% set p = r * 128 + block * 32 + k %}
    {% set s = p % in0_d3 %}
    {% if p < n * in0_d3 and (s % 8 == 0 or p % 128 == 0) %}
    {% set count = [8, in0_d3-s, 128-(p%128), n*in0_d3-p] | min %}
    {% if count == 8 %}{{ item(p, 8) }}{% else %}{% for j in range(count) %}{{ item(p+j, 1) }}{% endfor %}{% endif %}
    {% endif %}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {% if n == 4 %}{% if r == 0 %}{{ cr.mask_f0 }}{% else %}{{ cr.mask_f1 }}{% endif %}{% else %}{% if r == 0 %}{{ cr.mask_t0 }}{% else %}{{ cr.mask_t1 }}{% endif %}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; DEC LR2 1 ;;
plane:
    SET LR11 CR0 ;;
    {% if in0_d2 // 4 %}
groups:
    {{ group(4) }}
    {% for i in range(4) %} ADD LR1 LR1 {{ cr.height_stride }} ;; {% endfor %}
    INC LR11 1 ; BLT.S LR11 {{ cr.group_stop }} groups ;;
    {% endif %}
    {% if in0_d2 % 4 %}
    {{ group(in0_d2 % 4) }}
    {% for i in range(in0_d2 % 4) %} ADD LR1 LR1 {{ cr.height_stride }} ;; {% endfor %}
    {% endif %}
    INC LR10 1 ; BLT.S LR10 {{ cr.plane_stop }} plane ;;
    HALT ;;
