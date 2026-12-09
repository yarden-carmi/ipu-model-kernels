{% macro segment(start, count, dest, tag) %}
    SET LR2 LR15 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    {% for i in range(0, start * ((in0_d1 + 127) // 128), 255) %}INC LR2 {{ [255, start * ((in0_d1 + 127) // 128) - i]|min }} ;;{% endfor %}
    {% if dest %}ADDBI LRD6 {{ dest }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% for i in range(0, count - 3, 255) %}INC LR8 {{ [255, count - 3 - i]|min }} ;;{% endfor %}
    {% if count > 1 %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
{{ tag }}:
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if count > 3 %}; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }}{% endif %} ;;
    {% endif %}{% endif %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 LR12 ; SET LR9 CR0 ;;
channel:
    {% for row in range((4 * out0_d3 + 127) // 128) %}
      {% for h in range(4) %}
        {% set lo = [row * 128, h * out0_d3]|max %}
        {% set hi = [(row + 1) * 128, (h + 1) * out0_d3]|min %}
        {% if hi > lo %}{{ segment(lo, hi-lo, lo-row*128, 'g_' ~ row ~ '_' ~ h) }}{% endif %}
      {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    ADDBI LRD4 1 ; INC LR10 1 ; INC LR9 1 ;;
    BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR15 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
