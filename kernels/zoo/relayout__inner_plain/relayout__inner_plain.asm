{# Gather each packed group from the original rows. #}
{% macro group(n, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR3 LR14 ;;
{% for c in range(n) %}
    SET LR11 LR3 ;;
{% for b in range(in0_d0) %}
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 {% if c or b %}; ADDBI LRD6 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR11 LR11 {{ cr.batch_stride }} ;;
{% endfor %}
    ADD LR3 LR3 {{ cr.chunks }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR2 1 ;;
pixel:
    SET LR14 LR15 ; SET LR10 CR0 ;;
{% if in0_d1 // 16 %}
group_loop:
    {{ group(16, cr.mask) }}
    SET LR14 LR3 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.full_groups }} group_loop ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{ group(in0_d1 % 16, cr.tailmask) }}
{% endif %}
    INC LR9 1 ; INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} no_wrap ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR15 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.width }} pixel ;;
    HALT ;;
