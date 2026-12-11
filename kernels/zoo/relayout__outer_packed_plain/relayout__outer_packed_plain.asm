{# Gather height values from the packed-channel input into each output row. #}
{% macro gather(label, count, mask, size) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    SUB LR3 LR3 {{ cr.row_step }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ;;
{% if size > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ;;
{% if size > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ; ADDBI LRD6 1 ; BLT.S LR6 {{ count }} {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.row_step }} {% if size > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR15 CR0 ; DEC LR2 1 ;;
channel:
    SET LR1 CR0 ; SET LR10 LR12 ;;
batch:
    SET LR14 LR10 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR11 ;;
pixel:
    SET LR3 LR14 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 > 1 %}
    SET LR8 CR0 ;;
{% for i in range(((in0_d2 // 128) + 254) // 255) %}
    INC LR8 {{ [255, in0_d2 // 128 - i * 255]|min }} ;;
{% endfor %}
full_chunk:
{% endif %}
    {{ gather('full_height', cr.height_full_limit, cr.active, 128) }}
{% if in0_d2 // 128 > 1 %}
    DEC LR8 1 ; BNE LR8 CR0 full_chunk ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_height', cr.height_tail_count, cr.height_tail, in0_d2 % 128) }}
{% endif %}
    INC LR9 1 ; INC LR13 1 ; ADDB LRD4 {{ cr.channels }} ;;
    BLT.S LR13 {{ cr.source_pack }} no_wrap ;;
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR11 ;;
{% set width_step = (in0_d1 * ([1, 128 // in0_d1]|max) + 127) // 128 %}
{% for i in range((width_step + 254) // 255) %}
    INC LR14 {{ [255, width_step - i * 255]|min }} ;;
{% endfor %}
no_wrap:
    BLT.S LR9 {{ cr.width }} pixel ;;
    ADD LR10 LR10 {{ cr.plane_stride }} ; INC LR1 1 ;;
    {% if in0_d0 > 1 %}BLT.S LR1 {{ cr.batches_limit }} batch ;;{% endif %}
    INC LR15 1 ; INC LR11 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR11 LR8 no_channel_wrap ;;
    SET LR11 CR0 ; INC LR12 1 ;;
no_channel_wrap:
    BLT.S LR15 {{ cr.channels }} channel ;;
    HALT ;;
