{# Gather a column of height positions for each width and channel. #}
{% macro row(n, tag, mask) %}
    SET LR2 LR10 ; SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if n > 2 %}
    INC LR4 {{ n - 3 }} ;;
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADDBI LRD8 1 ; INC LR3 1 ; BLT.S LR3 LR4 gather_{{ tag }} ;;
{% endif %}
    ADDBI LRD8 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.stride }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR10 LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ;
    SET LR11 LR12 ;;
width:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    SET LR10 LR11 ;;
channel:
    SET LR5 CR0 ;;
{% if in0_d2 >= 128 %}
height:
    {{ row(128, 'full', cr.active) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.height_limit }} height ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ row(in0_d2 % 128, 'tail', cr.tail) }}
{% endif %}
    SET LR10 LR11 ; ADDBI LRD6 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.channel_limit }} next_channel ;;
    B width_end ;;
next_channel:
{% if in0_d1 > 128 %}
    BNE LR6 {{ cr.lane_wrap }} channel ;;
    SET LR6 CR0 ; SET LR7 CR0 ; INC LR11 1 ;;
    SET LR10 LR11 ;;
{% endif %}
    B channel ;;
width_end:
    ADD LR12 LR12 {{ cr.widthstep }} ;;
    SET LR11 LR12 ; INC LR13 1 ; BLT.S LR13 {{ cr.width_limit }} width ;;
    ADD LR12 LR12 {{ cr.batch_advance }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_last }} batch ;;
    HALT ;;
