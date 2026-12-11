{# Transpose channel lanes into width lanes, directly between handed layouts. #}
{% macro gather(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.full_width_step }} ;;
{% if count > 33 %}
{{ tag }}_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.full_width_step }} ; ADDBI LRD6 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.lane_last if count == 128 else cr.width_chunk_last }}.L {{ tag }}_loop ;;
{% else %}
{% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.full_width_step }} ; ADDBI LRD6 1 ;;
{% endfor %}
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ;;
    DEC LR13 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR14 LR10 ; SET LR15 CR0 ;;
channel:
    SET LR9 LR14 ; SET LR12 CR0 ;;
height:
    SET LR3 LR9 ;;
{% if in0_d3 // 128 %}
    SET LR2 CR0 ;;
full_chunks:
    {{ gather(128, cr.active, 'full') }}
    ADD LR3 LR3 {{ cr.full_width_step }} ; INC LR2 1 ; BLT.S LR2 {{ cr.width_chunk_last }}.H full_chunks ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ gather(in0_d3 % 128, cr.single_tail, 'tail') }}
{% endif %}
    ADD LR9 LR9 {{ cr.input_batch_stride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.height_count }} height ;;
    ADDBI LRD4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_loop_last }} next_channel ;;
    ADD LR10 LR10 {{ cr.batch_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch_loop_last }} batch ;;
    HALT ;;
next_channel:
    INC LR15 1 ; BLT.S LR15 {{ cr.lane_last }}.H channel ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ; B channel ;;
