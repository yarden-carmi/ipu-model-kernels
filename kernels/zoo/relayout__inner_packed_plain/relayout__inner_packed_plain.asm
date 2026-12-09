{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;; SET LR2 LR3 ;; SET LR3 CR0 ;;
    {% if in0_d1 == 1 %}
    BGT.S LR9 CR0 cached_{{ tag }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
cached_{{ tag }}:
    {% else %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    {% endif %}
    {% if count > 1 %}
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ; ADD LR2 LR2 {{ cr.channel_stride }} ;;
    {% if count > 2 %}
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ; ADD LR2 LR2 {{ cr.channel_stride }} ; ADDBI LRD6 1 ;;
    {% endfor %}
    {% else %}
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
{{ tag }}:
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ; ADD LR2 LR2 {{ cr.channel_stride }} ; ADDBI LRD6 1 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}
    {% endif %}{% endif %}
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_stride }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR3 LR2 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ;;
batch:
    SET LR14 LR12 ; SET LR11 CR0 ; SET LR9 CR0 ;; SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
height:
    SET LR15 CR0 ;;
pixel:
    SET LR3 LR14 ; SET LR10 CR0 ;;
    {% if in0_d1 // 128 %}
channels:
    {{ chunk(128, cr.active, 'full') }}
    INC LR10 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR10 {{ cr.full_channels }} channels{% endif %} ;;
    {% endif %}
    {% if in0_d1 % 128 %}{{ chunk(in0_d1 % 128, cr.tail_channels, 'tail') }}{% endif %}
    ADDBI LRD4 1 ; INC LR9 1 ; INC LR15 1 ;;
    BLT.S LR9 {{ cr.lanes }} no_wrap ;;
    SET LR9 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR14 1 ;;
no_wrap:
    {% if in0_d3 > 1 %}BLT.S LR15 {{ cr.width }} pixel ;;{% endif %}
    INC LR11 1 ;;
    {% if in0_d2 > 1 %}BLT.S LR11 LR0 next_height ;;{% endif %}
    ADD LR12 LR12 {{ cr.batch_stride }} {% if in0_d0 > 1 %}; BLT.S LR12 {{ cr.batch_end }} batch{% endif %} ;;
    HALT ;;
next_height:
    {% if in0_d2 > 1 %}
    {# At a packed group boundary, skip the unused rows of the padded group. #}
    {% if in0_d2 > 1 %}
    {% set p = 8 %}
    {% if p == 1 %}
    ADD LR14 LR14 {{ cr.group_skip }} ; SET LR9 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
    {% else %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.pack }} height ;;
    SET LR13 CR0 ; ADD LR14 LR14 {{ cr.group_skip }} ; SET LR9 CR0 ;; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% endif %}
    B height ;;
    {% endif %}
    {% endif %}
    HALT ;;
