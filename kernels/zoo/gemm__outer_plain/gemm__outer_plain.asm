{# Input channels are lanes; broadcast them against output-channel weights. #}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR7 CR0 ;;
xloop:
    SET LR8 CR0 ;;
yloop:
    SET LR2 LR6 ; SET LR9 LR8 ;;
    ADD LR2 LR2 LR7 ;;
    {# Advance input by y * width * channel chunks. #}
    BEQ LR9 CR0 input_ready ;;
advance_y:
    ADD LR2 LR2 {{ cr.packed_width }} ; DEC LR9 1 ;;
    BNE LR9 CR0 advance_y ;;
input_ready:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR3 LR2 ; SET LR12 {{ cr.k }} ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
    {{ loadw() }} ;;
    {{ mac('CR1', true) }} ; {{ loadw() }} ;;
    {{ mac('CR1') }} ;;
channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ loadw() }} ;;
    {{ mac('LR1') }} ; {{ loadw() }} ; INC LR1 1 ;;
    {{ mac('LR1') }} ; DEC LR12 1 ; BEQ LR12 CR1 channel_done ;;
    BLT.S LR1 {{ cr.pitch }} channel ;;
    SET LR1 CR0 ; INC LR3 1 ;;
    DEC LR1 1 ; B channel ;;
channel_done:
    DEC LR11 1 ;;
    BEQ LR11 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.spatial }} yloop ;;
    INC LR7 {{ (in0_d1 + 127) // 128 }} ;;
    BLT.S LR7 {{ cr.packed_width }} xloop ;;
    ADD LR6 LR6 {{ cr.batch_stride }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
