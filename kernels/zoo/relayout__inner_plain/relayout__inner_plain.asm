{# Gather each channel at the current spatial position into an output row. #}
{% macro width_block(tag, count, limit) %}
    SET LR11 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
width_{{tag}}:
    SET LR8 LR14 ;;
    {% if in0_d1 // 128 %}
    SET LR10 CR0 ;;
chunk_{{tag}}:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
gather_full_{{tag}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR8 LR8 {{cr.plane}} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 {{cr.lane_last}} gather_full_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR10 1 ; BLT.S LR10 {{cr.width_chunk_limits}}.H chunk_{{tag}} ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    {% if in0_d1 % 128 <= 32 %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% for i in range(in0_d1 % 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 7{% if i %} ; ADDBI LRD6 1{% endif %}{% if not loop.last %} ; ADD LR8 LR8 {{cr.plane}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% endif %} ;;
    {% endfor %}
    {% else %}
gather_tail_{{tag}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR8 LR8 {{cr.plane}} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 {{cr.channel_tail_count}} gather_tail_{{tag}} ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_channels}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
    ADDBI LRD4 1 ; INC LR11 1 ; BLT.S LR11 {{limit}} width_{{tag}} ;;
    INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; DEC LR1 1 ;;
batch:
    SET LR3 LR2 ; SET LR12 CR0 ;;
height:
    SET LR14 LR3 ;;
    {% if in0_d3 // 128 %}
    SET LR15 CR0 ;;
width_chunk:
    {{width_block('full', 128, cr.lane_last)}}
    INC LR15 1 ; BLT.S LR15 {{cr.width_chunk_limits}}.L width_chunk ;;
    {% endif %}
    {% if in0_d3 % 128 %}
    {{width_block('tail', in0_d3 % 128, cr.width_tail_count)}}
    {% endif %}
    ADD LR3 LR3 {{cr.height_stride}} ; INC LR12 1 ; BLT.S LR12 {{cr.height_batch_limits}}.L height ;;
    ADD LR2 LR2 {{cr.input_batch_new}} ; INC LR13 1 ; BLT.S LR13 {{cr.height_batch_limits}}.H batch ;;
    HALT ;;
