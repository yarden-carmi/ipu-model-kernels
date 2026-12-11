{# Gather channel rows for each batch, height and width position. #}
{% macro gather(label, n, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SUB LR3 LR3 {{ cr.source_channel_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_channel_stride }} ;;
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_channel_stride }} ; INC LR8 2 ;;
{% if n > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_channel_stride }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if n > 1 %}; ADDBI LRD6 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 LR15 ;;
height:
    SET LR9 CR0 ; SET LR10 LR14 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADDB LRD4 LR13 ;;
width:
{% if in0_d1 == 1 %}
    SET LR3 LR10 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR10 LR10 {{ cr.height_chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.dimensions }}.L width ;;
{% else %}
    SET LR3 LR10 ;;
{% if in0_d1 // 128 %}
    SET LR1 CR0 ;;
channels:
    {{ gather('channel_gather', 128, cr.gather_counts ~ '.L') }}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; ADD LR3 LR3 {{ cr.source_channel_stride }} ;;
    BLT.S LR1 {{ cr.channel_groups }} channels ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather('tail_gather', in0_d1 % 128, cr.gather_counts ~ '.H') }}
    ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR10 LR10 {{ cr.height_chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.dimensions }}.L width ;;
{% endif %}
    INC LR12 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.lane_last }} height_nowrap ;;
    SET LR13 CR0 ; INC LR14 1 ;;
height_nowrap:
    BLT.S LR12 {{ cr.dimensions }}.H height ;;
    ADD LR15 LR15 {{ cr.input_batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
