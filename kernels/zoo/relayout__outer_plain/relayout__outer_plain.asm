{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {% for i in range(0, count - 3, 255) %}INC LR8 {{ [255, count - 3 - i]|min }} ;;{% endfor %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.height_stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.height_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% else %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.height_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if count > 3 %}; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }}{% endif %} ;;
    {% endif %}
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.height_stride }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR1 1 ;;
channel:
    SET LR12 LR3 ; SET LR11 CR0 ;;
batch:
    SET LR14 LR12 ; SET LR15 CR0 ;;
width:
    SET LR2 LR14 ; SET LR9 CR0 ;;
    {% if in0_d2 // 128 %}
height_full:
    {{ chunk(128, cr.active, 'full_pixels') }}
    INC LR9 1 {% if in0_d2 // 128 > 1 %}; BLT.S LR9 {{ cr.full_height_limit }} height_full{% endif %} ;;
    {% endif %}
    {% if in0_d2 % 128 %}{{ chunk(in0_d2 % 128, cr.height_tail, 'tail_pixels') }}{% endif %}
    ADD LR14 LR14 {{ cr.width_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.width_limit }} width ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches_limit }} batch ;;
    ADDBI LRD4 1 ; INC LR13 1 ; INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR13 {{ cr.channels_limit }} channel ;;
    HALT ;;
