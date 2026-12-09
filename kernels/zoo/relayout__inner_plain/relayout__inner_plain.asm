{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.input_chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.input_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if count > 3 %}; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }}{% endif %} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.input_chunks }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR12 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ;;
column:
    SET LR2 LR14 ; SET LR9 CR0 ;;
    {% if 0 < in0_d1 // 128 <= 32 %}
    {% for i in range(in0_d1 // 128) %}{{ chunk(128, cr.active, 'pixels_' ~ i) }}{% endfor %}
    {% elif in0_d1 // 128 > 32 %}
full:
    {{ chunk(128, cr.active, 'pixels') }}
    INC LR9 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR9 {{ cr.full_last }} full{% endif %} ;;
    {% endif %}
    {% if in0_d1 % 128 %}{{ chunk(in0_d1 % 128, cr.tail, 'tail_pixels') }}{% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ; INC LR10 1 ;;
    {% if in0_d2 > 128 %}
    BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR13 {{ cr.columns_last }} column ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches_last }} batch ;;
    HALT ;;
