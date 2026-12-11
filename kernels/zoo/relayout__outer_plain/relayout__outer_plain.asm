{# Gather width rows for one height lane, in each channel plane. #}
{% macro gather(label, count, mask, size) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 1 ; SUB LR3 LR3 {{ cr.row_step }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ;;
{% if size > 1 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_step }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ count }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR10 CR0 ; DEC LR2 1 ;;
plane:
    SET LR11 CR0 ; SET LR14 LR15 ; SET LR12 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
height:
    SET LR3 LR14 ;;
{% if in0_d3 // 128 %}
    SET LR1 CR0 ;;
chunk:
    {{ gather('full_width', cr.lanes, cr.active, 128) }}
    ADD LR3 LR3 {{ cr.row_step }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ gather('tail_width', cr.width_rem, cr.width_tail, in0_d3 % 128) }}
{% endif %}
    INC LR11 1 ; INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} no_wrap ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    BLT.S LR11 {{ cr.height }} height ;;
    ADD LR15 LR15 {{ cr.plane_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.planes }} plane ;;
    HALT ;;
