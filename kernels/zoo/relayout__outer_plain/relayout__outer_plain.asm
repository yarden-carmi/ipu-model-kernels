{% macro gather(label, size, mask, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SUB LR3 LR3 {{ cr.width }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width }} ; SET LR13 CR0 ;;
{% if size > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width }} ;;
{% if size > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.width }} ; ADDBI LRD6 1 ; INC LR13 1 ; BLT.S LR13 {{ limit }} {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if size > 1 %}; ADDBI LRD6 1{% endif %} ; ADD LR3 LR3 {{ cr.width }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR10 LR12 ; SET LR11 CR0 ; SET LR14 CR0 ;;
channel:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR3 LR10 ;;
    ADDB LRD4 LR11 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 > 1 %}
    SET LR8 CR0 ;;
full_chunk:
{% endif %}
    {{ gather('full_gather', 128, cr.active, cr.limit) }}
{% if in0_d2 // 128 > 1 %}
    INC LR8 1 ; BLT.S LR8 {{ cr.full_chunks }} full_chunk ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_gather', in0_d2 % 128, cr.tail, cr.tail_limit) }}
{% endif %}
    INC LR11 1 ; INC LR14 1 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR11 LR9 no_wrap ;;
    SET LR11 CR0 ; INC LR10 1 ;;
no_wrap:
    BLT.S LR14 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.plane }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
