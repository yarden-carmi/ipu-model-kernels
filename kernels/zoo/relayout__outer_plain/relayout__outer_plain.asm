{# Each channel is in a distinct input row; gather one lane per row. #}
{% macro gather(label, count, mask) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    SET LR3 LR10 ;;
    INC.MODP2 LR3 CR0 7 ;;
    ADDB LRD4 LR3 ; SET LR8 CR0 ;;
    SUB LR3 LR14 {{ cr.channel_stride_new }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride_new }} ;;
{% if count > 1 %}
{% if count <= 34 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride_new }} ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride_new }} ; INC LR8 1 ;;
{% endif %}
{% if count > 2 %}
{% if count <= 34 %}
{% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride_new }} ; ADDBI LRD6 1 ;;
{% endfor %}
{% else %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_stride_new }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR1 {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
batch:
    SET LR10 CR0 ;;
height:
    SET LR13 LR12 ; SET LR9 CR0 ;;
width:
    SET LR14 LR13 ; SET LR15 CR0 ;;
{% if in0_d1 >= 128 %}
    SET LR1 CR0 ;;
    INC LR1 126 ;;
chunk:
    {{ gather('full_gather', 128, cr.active) }}
    ADD LR14 LR14 {{ cr.chunk_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.chunks }} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    SET LR1 CR0 ;;
{% if in0_d1 % 128 > 2 %}
    INC LR1 {{ in0_d1 % 128 - 2 }} ;;
{% endif %}
    {{ gather('tail_gather', in0_d1 % 128, cr.tail_channels) }}
{% endif %}
    ADD LR13 LR13 {{ cr.stride }} ; INC LR9 1 ; BLT.S LR9 {{ cr.width }} width ;;
    INC LR10 1 ;;
    SET LR3 LR10 ;;
    INC.MODP2 LR3 CR0 7 ; BNE LR3 CR0 height_nowrap ;;
    INC LR12 1 ;;
height_nowrap:
    BLT.S LR10 {{ cr.height }} height ;;
    ADD LR12 LR12 {{ cr.batch_adjust }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches_count }} batch ;;
    HALT ;;
