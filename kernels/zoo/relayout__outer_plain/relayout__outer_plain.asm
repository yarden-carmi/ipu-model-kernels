{% set pack = [in0_d2, 128 // in0_d3]|min %}
{% set full = pack * in0_d3 %}
{% set groups = in0_d2 // pack %}
{% set rem = (in0_d2 % pack) * in0_d3 %}
{% macro row(n, label) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ;;
    BLT.S LR8 {{ cr.width }} {{ label }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ;;
batch:
    SET LR12 LR2 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR3 LR12 ; SET LR10 CR0 ;;
{% if groups %}
group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
pixel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ cr.width }} pixel ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.height_limit }} group ;;
{% endif %}
{% if rem %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;; INC LR9 {{ rem }} ;;
remainder:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 LR9 remainder ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
    ADDBI LRD4 1 ; INC LR11 1 ; INC LR15 1 ;;
{% if in0_d1 > 128 %}
    SET LR9 CR0 ;; INC LR9 128 ;;
    BLT.S LR15 LR9 no_channel_chunk ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
no_channel_chunk:
{% endif %}
    BLT.S LR11 {{ cr.channels }} channel ;;
    ADD LR2 LR2 {{ cr.batch_stride }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.batches }} batch ;;
    HALT ;;
