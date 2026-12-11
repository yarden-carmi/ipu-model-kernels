{# Each four-channel group occupies one padded run of width*4 elements. #}
{% macro element(slot, tag) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 LR3 ;;
    ADDB LRD4 LR8 {% if (slot * in0_d3) // 128 %}; INC LR13 {{ (slot * in0_d3) // 128 }}{% endif %} ;;
{% set rem = (slot * in0_d3) % 128 %}
{% if rem %}
    SET LR0 CR0 ;;
    INC LR0 {{ 128 - rem }} ;;
    BLT.S LR8 LR0 {{ tag }}_low ;;
    ADDBI LRD4 {{ rem - 128 }} ; INC LR13 1 ; B {{ tag }}_load ;;
{{ tag }}_low:
    ADDBI LRD4 {{ rem }} ;;
{{ tag }}_load:
{% endif %}
    SET LR0 CR0 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 CR0 ; SET LR14 LR15 ;;
height:
    SET LR9 CR0 ; SET LR10 LR14 ; SET LR8 CR0 ;;
{% if in0_d1 == 1 %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
{% endif %}
width:
{% if in0_d1 == 1 %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR3 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d1 // 128 %}
    SET LR1 CR0 ;;
channels:
    SET LR6 CR0 ; SET LR7 CR0 ;;
group_full:
{% for slot in range(4) %}{{ element(slot, 'full' ~ slot) }}{% endfor %}
    ADD LR3 LR3 {{ cr.source_channel_stride }} ; INC LR1 1 ;;
    BGE.S LR6 CR0 group_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% if in0_d1 // 128 > 1 %}
    BLT.S LR1 {{ cr.channel_groups }} channels ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
{% if (in0_d1 % 128) // 4 %}
group_tail:
{% for slot in range(4) %}{{ element(slot, 'tail' ~ slot) }}{% endfor %}
    ADD LR3 LR3 {{ cr.source_channel_stride }} ; INC LR1 1 ; BLT.S LR1 {{ cr.gather_counts }}.L group_tail ;;
{% endif %}
{% for slot in range(in0_d1 % 4) %}{{ element(slot, 'last' ~ slot) }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endif %}
    INC LR9 1 {% if in0_d1 == 1 %}; ADDBI LRD4 1{% endif %} ; BLT.S LR9 {{ cr.dimensions }}.L width_advance ;;
    ADD LR14 LR14 {{ cr.height_chunks }} ; INC LR12 1 ; BLT.S LR12 {{ cr.dimensions }}.H height ;;
    ADD LR15 LR15 {{ cr.input_batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
width_advance:
    INC LR8 1 ; BLT.S LR8 {{ cr.lane_last }} width ;;
    SET LR8 CR0 ; INC LR10 1 {% if in0_d1 == 1 %}; SET LR4 CR0{% endif %} ;;
{% if in0_d1 == 1 %}    SET LR5 CR0 ;;{% endif %}
    B width ;;
