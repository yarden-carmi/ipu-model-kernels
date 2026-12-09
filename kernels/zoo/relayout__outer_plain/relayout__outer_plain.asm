{# Transpose the channel lanes into height lanes, reading the producer in place. #}
{% macro height(tag, limit, mask, single=false) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
height_{{ tag }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD6 1 ; ADD LR2 LR2 {{ cr.stride }} ; INC LR8 1 ; BLT.S LR8 {{ limit }} height_{{ tag }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR10 CR0 ; SET LR13 LR12 ;;
batch:
    SET LR9 CR0 ; SET LR14 LR13 ;;
width:
    SET LR2 LR14 ;;
{% if in0_d2 >= 128 %}
    SET LR15 CR0 ;;
full:
    {{ height('full', cr.hlimit, cr.active) }}
    INC LR15 1 ; BLT.S LR15 {{ cr.fullchunks }} full ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d2 % 128 }} ;;
    {{ height('tail', 'LR15', cr.tail, in0_d2 % 128 == 1) }}
{% endif %}
    ADD LR14 LR14 {{ cr.widthstep }} ; INC LR9 1 ; BLT.S LR9 {{ cr.wlimit }} width ;;
    ADD LR13 LR13 {{ cr.batchstep }} ; INC LR10 1 ; BLT.S LR10 {{ cr.nlimit }} batch ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
    INC LR11 1 ; INC LR3 1 ; ADDBI LRD4 1 ; BLT.S LR3 LR15 next_channel ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
next_channel:
    BLT.S LR11 {{ cr.climit }} channel ;;
    HALT ;;
