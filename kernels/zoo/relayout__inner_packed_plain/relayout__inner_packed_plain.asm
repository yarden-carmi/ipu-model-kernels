{% macro part(x, length, tag) %}
    SET LR15 CR0 ; SET LR14 CR0 ;;
    {% if length > 1 %}INC LR14 {{ length - 1 }} ;;{% endif %}
pixel_{{ tag }}:
    {% for chunk in range((in0_d2 + 127) // 128) %}
    {% set n = [128, in0_d2 - chunk * 128]|min %}
    SET LR2 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if chunk %}INC LR2 {{ chunk * 32 * ((in0_d3 * 4 + 127) // 128) }} ;;{% endif %}
    {% if n >= 4 %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if n // 4 > 1 %}INC LR9 {{ n // 4 - 1 }} ;;{% endif %}
    {% if in0_d3 * 4 <= 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endif %}
group_{{ tag }}_{{ chunk }}:
    {% if in0_d3 * 4 <= 128 %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    {% if x %}ADDBI LRD4 {{ x }} ;;{% endif %}
    ADDB LRD4 LR15 ;;
    {% for slot in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if slot %}; ADDBI LRD4 {{ in0_d3 }} ; ADDBI LRD6 1{% endif %} {% if loop.last %}; ADD LR2 LR2 {{ cr.group_rows }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
    {% endfor %}
    ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR9 group_{{ tag }}_{{ chunk }} ;;
    {% else %}
    {% for slot in range(4) %}
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% set start = slot * in0_d3 + x %}
    {% if start // 128 %}INC LR3 {{ start // 128 }} ;;{% endif %}
    {% if start % 128 %}ADDBI LRD4 {{ start % 128 }} ;;{% endif %}
    ADDB LRD4 LR15 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 {{ 0 if slot == 0 else 1 }} ;;
    {% endfor %}
    ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.group_rows }} ; INC LR8 1 ; BLT.S LR8 LR9 group_{{ tag }}_{{ chunk }} ;;
    {% endif %}
    {% endif %}
    {% for slot in range(n % 4) %}
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% set start = slot * in0_d3 + x %}
    {% if start // 128 %}INC LR3 {{ start // 128 }} ;;{% endif %}
    {% if start % 128 %}ADDBI LRD4 {{ start % 128 }} ;;{% endif %}
    ADDB LRD4 LR15 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if slot %}; ADDBI LRD6 1{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    INC LR15 1 ; BLT.S LR15 LR14 pixel_{{ tag }} ;;
{% endmacro %}
{% set boundaries = [0, in0_d3] %}
{% for slot in range(4) %}
{% for k in range((4 * in0_d3 + 127) // 128 + 1) %}
{% set v = k * 128 - slot * in0_d3 %}
{% if v > 0 and v < in0_d3 and v not in boundaries %}{% set _ = boundaries.append(v) %}{% endif %}
{% endfor %}
{% endfor %}
{% set bounds = boundaries | sort %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR1 1 ;;
plane:
    {% for i in range(bounds | length - 1) %}
    {{ part(bounds[i], bounds[i+1] - bounds[i], i) }}
    {% endfor %}
    ADD LR10 LR10 {{ cr.plane_rows }} ; INC LR11 1 ; BLT.S LR11 {{ cr.plane_last }} plane ;;
    HALT ;;
