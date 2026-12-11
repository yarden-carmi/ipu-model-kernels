{# Traverse packed output rows; gather each channel from its input row. #}
{% macro gather(label) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR5 CR0 ;;
    SET LR4 CR0 ; ADDB LRD6 LR10 ;;
    ADDB LRD4 LR11 ; SUB LR3 LR14 {{ cr.stride }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ;;
{% if in0_d1 > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ; INC LR8 1 ;;
{% if in0_d1 > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ lr.channel_loop }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR14 LR12 ; SET LR11 CR0 ; SET LR13 CR0 ;;
group:
    SET LR9 CR0 ; SET LR10 CR0 ;;
pixel:
    {{ gather('channel') }}
    ADD LR10 LR10 {{ cr.channels }} ; INC LR9 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} nowrap ;;
    SET LR11 CR0 ; INC LR14 1 ;;
nowrap:
{% set p = [1, 128 // in0_d1] | max %}
{% if in0_d2 % p %}
    SET LR3 LR13 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} full_pixels ;;
    SET LR8 CR0 ; INC LR8 {{ in0_d2 % p }} ;;
    BLT.S LR9 LR8 pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    B group_done ;;
full_pixels:
{% endif %}
    BLT.S LR9 {{ cr.pack }} pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.regular_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
group_done:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.groups }} group ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
