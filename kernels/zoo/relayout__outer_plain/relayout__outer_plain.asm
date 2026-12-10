{# Each input row contributes only one element to a given output row. #}
{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count == 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR8 15 ;;
{{ tag }}_blocks:
    {% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if i == 7 %}; DEC LR8 1 ; BGT.S LR8 CR1 {{ tag }}_blocks{% endif %} ;;
    {% endfor %}
    {% for i in range(6) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.channel_chunks }} ;;
    {% else %}
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% else %}
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}{% endif %}{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if count > 1 %}; ADDBI LRD6 1{% endif %} ; ADD LR2 LR2 {{ cr.channel_chunks }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR3 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR2 LR14 ;;
    {% if in0_d2 // 128 %}
    {% if in0_d2 // 128 <= 32 %}
    {% for tile in range(in0_d2 // 128) %}
    {{ chunk(128, cr.active, 'full_rows_' ~ tile) }}
    {% endfor %}
    {% else %}
    SET LR9 CR0 ;;
width_full:
    {{ chunk(128, cr.active, 'full_rows') }}
    INC LR9 1 {% if in0_d2 // 128 > 1 %}; BLT.S LR9 {{ cr.full_width_count }} width_full{% endif %} ;;
    {% endif %}
    {% endif %}
    {% if in0_d2 % 128 %}{{ chunk(in0_d2 % 128, cr.single_tail, 'tail_rows') }}{% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ;; INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    SET LR8 CR0 ;; INC LR8 128 ;; BLT.S LR10 LR8 no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR14 1 ;;
no_wrap:
    {% endif %}
    {% if in0_d1 > 1 %}BLT.S LR13 {{ cr.channels_limit }} channel ;;{% endif %}
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR11 1 {% if in0_d0 > 1 %}; BLT.S LR11 {{ cr.batches_limit }} batch{% endif %} ;;
    HALT ;;
