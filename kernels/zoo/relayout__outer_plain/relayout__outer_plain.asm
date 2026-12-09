{# Transpose input channel lanes into output width lanes, one output row at a time. #}
{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% else %}
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}
    {% endif %}{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ;;
batch:
    SET LR12 CR0 ;;
height:
    SET LR13 CR0 ; SET LR10 CR0 ; SET LR3 LR14 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR2 LR3 ; SET LR9 CR0 ;;
    {% if in0_d3 // 128 %}
width_full:
    {{ chunk(128, cr.active, 'full_pixels') }}
    INC LR9 1 {% if in0_d3 // 128 > 1 %}; BLT.S LR9 {{ cr.width_chunks }} width_full{% endif %} ;;
    {% endif %}
    {% if in0_d3 % 128 %}{{ chunk(in0_d3 % 128, cr.single_tail, 'tail_pixels') }}{% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ; INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR10 LR8 no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 1 ;;
no_wrap:
    {% endif %}
    {% if in0_d1 > 1 %}BLT.S LR13 {{ cr.channels_limit }} channel ;;{% endif %}
    ADD LR14 LR14 {{ cr.height_stride }} ; INC LR12 1 {% if in0_d2 > 1 %}; BLT.S LR12 {{ cr.height_last }} height{% endif %} ;;
    INC LR11 1 {% if in0_d0 > 1 %}; BLT.S LR11 {{ cr.batch_last }} batch{% endif %} ;;
    HALT ;;
