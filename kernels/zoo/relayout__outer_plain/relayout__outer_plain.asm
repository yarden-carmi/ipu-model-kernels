{# Move each height value from its input channel lane into the packed output. #}
{% macro gather(label, size, limit) %}
    SET LR3 LR14 ; SET LR8 CR0 ;;
    SUB LR3 LR3 {{ cr.row_step }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ;;
{% if size > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ;;
{% if size > 2 %}
{% if size <= 32 %}
{% for i in range(size - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ; ADDBI LRD6 1 ;;
{% endfor %}
{{ label }}_unrolled:
{% else %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if size > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ADDBI LRD6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR1 CR0 ; SET LR12 LR15 ;;
channel:
    SET LR11 LR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC.MODP2 LR11 CR0 7 ;;
    ADDB LRD4 LR11 ; SET LR9 CR0 ; SET LR14 LR12 ;;
{% set p = [1, 128 // in0_d2]|max %}
{% if in0_d2 <= 128 %}
{% if in0_d3 // p %}
group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
pixel:
    {{ gather('height_loop', in0_d2, cr.height_count) }}
    ADD LR14 LR14 {{ cr.channel_chunks }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.pack_counts }}.L pixel ;;
    ACTIVATE.QUANTIZE identity {{ cr.masks }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.group_limit_new }} group ;;
{% endif %}
{% if in0_d3 % p %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
tail_pixel:
    {{ gather('tail_height_loop', in0_d2, cr.height_count) }}
    ADD LR14 LR14 {{ cr.channel_chunks }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.pack_counts }}.H tail_pixel ;;
    ACTIVATE.QUANTIZE identity {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% else %}
width_loop:
    SET LR11 LR14 ; SET LR10 CR0 ;;
height_chunk:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ gather('chunk_height_loop', 128, cr.pack_counts ~ '.L') }}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR14 LR3 {{ cr.row_step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.group_limit_new }} height_chunk ;;
{% if in0_d2 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ gather('remaining_height_loop', in0_d2 % 128, cr.height_count) }}
    ACTIVATE.QUANTIZE identity {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR14 LR11 {{ cr.channel_chunks }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.width }} width_loop ;;
{% endif %}
    INC LR1 1 ;;
    SET LR11 LR1 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 channel_no_wrap ;;
    INC LR12 1 ;;
channel_no_wrap:
    BLT.S LR1 {{ cr.channel_count }} channel ;;
    ADD LR15 LR15 {{ cr.batch_rows }} ; DEC LR13 1 ;;
    BNE LR13 CR0 batch ;;
    HALT ;;
