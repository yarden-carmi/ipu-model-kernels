{# Gather channels from each packed spatial position. #}
{% macro gather(tag, count, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.input_plane }} ;;
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - block * 32] | min) %}
    {% set pos = block * 32 + i %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.input_plane }}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
batch:
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
height:
    SET LR10 CR0 ;;
width:
    SUB LR3 LR12 {{ cr.input_plane }} ;;
    {% if in0_d1 // 128 %}
    SET LR8 CR0 ;;
chunks:
    {{ gather('full', 128, cr.active) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.chunks }} chunks ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ gather('tail', in0_d1 % 128, cr.tail_channels) }}
    {% endif %}
    ADDBI LRD4 1 ; INC LR15 1 ; INC LR10 1 ;;
    BLT.S LR15 {{ cr.lanes }} nowrap ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
nowrap:
    BLT.S LR10 {{ cr.width }} width ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.width_step }} same_group ;;
    SET LR14 CR0 ; BEQ LR15 CR0 same_group ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
same_group:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.width_rem }} height ;;
    BEQ LR15 CR0 batch_aligned ;;
    INC LR12 1 ;;
batch_aligned:
    SET LR13 CR0 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.plane_total }} batch_setup ;;
    HALT ;;
batch_setup:
    SET LR9 CR1 ; SET LR8 {{ cr.tail_count_new }} ;;
    SET LR10 CR0 ;;
    {% if in0_d1 // 128 %}
channel_count:
    INC LR8 128 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} channel_count ;;
    {% endif %}
batch_skip:
    BLT.S LR9 LR8 advance_channel ;;
    B batch ;;
advance_channel:
    ADD LR12 LR12 {{ cr.input_plane }} ; INC LR9 1 ; B batch_skip ;;
    HALT ;;
