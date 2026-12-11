{# Gather the height axis from width-lane input into height-lane output. #}
{% macro gather(n, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SUB LR3 LR3 {{ cr.width_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width_stride }} ; SET LR1 CR0 ;;
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width_stride }} ;;
{% if n > 2 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width_stride }} ; ADDBI LRD6 1 ; INC LR1 1 ; BLT.S LR1 {{ cr_count }} {{ tag }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_stride }} {% if n > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
plane_loop:
    SET LR8 CR0 ; SET LR9 LR10 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR13 CR0 ;;
width_loop:
    SET LR3 LR9 ;;
{% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
full_chunk:
{% set cr_count = cr.full_height_last %}
    {{ gather(128, cr.active, 'gather_full') }}
    INC LR12 1 ; BLT.S LR12 {{ cr.full_height_chunks }} full_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
{% set cr_count = cr.tail_height_last %}
    {{ gather(in0_d2 % 128, cr.height_tail, 'gather_tail') }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.width_last }} advance ;;
    ADD LR10 LR10 {{ cr.plane }} ; INC LR11 1 ; BLT.S LR11 {{ cr.planes_last }} plane_loop ;;
    HALT ;;
advance:
    ADDBI LRD4 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.lane_last }} width_loop ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    INC LR9 1 ; B width_loop ;;
