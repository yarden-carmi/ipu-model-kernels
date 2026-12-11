{% if out0_d3 <= 128 %}
{% macro row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR5 LR5 {{ cr.channelstep }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1 {% if prefetch %}; INC LR9 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR9 {{ cr.penheight }} height{% endif %} ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR6 LR7 ;;
channel:
    SET LR9 CR0 ; SET LR5 LR6 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
height:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    INC LR6 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.lastchannel }} channel ;;
    ADD LR7 LR7 {{ cr.batchstep }} ; INC LR10 1 ; BLT.S LR10 {{ cr.lastbatch }} batch ;;
    HALT ;;
{% else %}
{% macro add_row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 {{ cr.penheight }} ;;
    INC LR11 1 ;;
batch:
    SET LR8 CR0 ; SET LR6 LR7 ;;
channel:
    SET LR9 CR0 ; SET LR5 LR6 ;;
height:
    SET LR3 {{ cr.blocks }} ;;
    DEC LR3 1 ;;
block:
    {{ add_row(cr.full ~ '.L') }}
    DEC LR3 1 ; BLT.S CR1 LR3 block ;;
    {{ add_row(cr.tail ~ '.L') }}
    SUB LR5 LR5 {{ cr.blocks }} ;;
    ADD LR5 LR5 {{ cr.channelstep }} ; INC LR9 1 ; BLT.S LR9 LR11 height ;;
    ADD LR6 LR6 {{ cr.blocks }} ; INC LR8 1 ; BLT.S LR8 {{ cr.lastchannel }} channel ;;
    ADD LR7 LR7 {{ cr.batchstep }} ; INC LR10 1 ; BLT.S LR10 {{ cr.lastbatch }} batch ;;
    HALT ;;
{% endif %}
