{# Gather the height dimension from packed channels. #}
{% macro gather(label, count, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.height_step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if count > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR3 LR3 {{ cr.height_step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ limit }} {{ label }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.height_step }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
batch:
    SET LR10 LR14 ; SET LR11 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR1 CR0 ;;
pixel:
    SET LR3 LR10 ; SET LR5 CR0 ; SET LR4 CR0 ;;
    ADDB LRD4 LR11 ; SET LR8 CR0 ;;
{% if in0_d2 // 128 %}
chunk:
    {{ gather('full_gather', 127, cr.full_rep) }}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.height_step }} ; ADDBI LRD6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.full_chunks_new }} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_gather', in0_d2 % 128, cr.tail_rep) }}
    ACTIVATE.QUANTIZE identity {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} pixel_nowrap ;;
    SET LR11 CR0 ; INC LR10 1 ;;
pixel_nowrap:
    BLT.S LR1 {{ cr.dims }}.L pixel ;;
    INC LR9 1 ; INC LR15 1 ;;
    BLT.S LR9 {{ cr.dims }}.H channel_next ;;
    ADD LR14 LR14 {{ cr.batch_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.batch_count }} batch ;;
    HALT ;;
channel_next:
    SET LR4 CR0 ;;
    INC LR4 4 ;;
    BLT.S LR15 LR4 channel ;;
    SET LR15 CR0 ; BEQ LR11 CR0 channel ;;
    SET LR11 CR0 ; INC LR10 1 ; B channel ;;
