{# Gather height rows for each width position within a channel plane. #}
{% macro gather(label, count, mask, size) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SUB LR3 LR3 {{ cr.height_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.height_stride }} ;;
{% if size > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.height_stride }} ;;
{% if size > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.height_stride }} ; ADDBI LRD6 1 ; BLT.S LR6 {{ count }} {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.height_stride }} {% if size > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
plane:
    SET LR14 LR15 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
pixel:
    SET LR3 LR14 ;;
{% if in0_d2 // 128 %}
    SET LR1 CR0 ;;
chunk:
    {{ gather('full_height', cr.full, cr.active, 128) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.full_height_limit }} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_height', cr.height_remainder, cr.height_tail, in0_d2 % 128) }}
{% endif %}
    INC LR9 1 ; INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} no_wrap ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.width }} pixel ;;
    ADD LR15 LR15 {{ cr.channel_stride }} ; DEC LR10 1 ;;
    BNE LR10 CR0 plane ;;
    HALT ;;
