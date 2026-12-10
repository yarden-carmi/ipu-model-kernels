{# Gather each destination row from the corresponding spatial input rows. #}
{% macro gather(count, mask, first) %}
    {% if not first %} SET LR7 CR0 ;; {% endif %}
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - 32 * block] | min) %}
    {% set pos = block * 32 + i %}
    {% if pos == 0 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_step }} ; SET LR6 CR0 ; INC LR2 1 ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_step }}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ;;
plane:
    SET LR12 LR1 ; SET LR11 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR14 CR0 ;;
height:
    SUB LR3 LR12 {{ cr.source_step }} ; SET LR7 CR0 ;;
    {% for chunk in range(in0_d3 // 128) %}
    {{ gather(128, cr.active, chunk == 0) }}
    {% endfor %}
    {% if in0_d3 % 128 %}{{ gather(in0_d3 % 128, cr.width_tail, in0_d3 < 128) }}{% endif %}
    {% if in0_d2 <= 128 %}
    ADDBI LRD4 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.height_last }} height ;;
    {% else %}
    ADDBI LRD4 1 ; INC LR11 1 ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.lanes }} same_chunk ;;
    INC LR12 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
same_chunk:
    BLT.S LR11 {{ cr.height }} height ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.source_plane }} ; INC LR13 1 ; BLT.S LR13 {{ cr.plane_stop }} plane ;;
    HALT ;;
