{# Gather one pixel from consecutive channels; the pipelined loop places one
   broadcast scalar per accumulator lane. #}
{% macro gather(label, count, limit, mask) %}
    SET LR8 CR0 ; SUB LR3 LR3 {{ cr.channel_stride }} ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    DEC LR8 1 ;;
{% if count > 1 %}
{{ label }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 1 ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ; SET LR12 CR0 ;;
batch:
    SET LR14 LR15 ; SET LR4 CR0 ; SET LR9 CR0 ;;
pixel:
    SET LR3 LR14 ;;
{% if in0_d1 // 128 %}
    SET LR1 CR0 ;;
chunk:
    {{ gather('full_loop', 128, cr.full_limit, cr.active) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather('tail_loop', in0_d1 % 128, cr.tail_limit, cr.tail_channels) }}
{% endif %}
    INC LR4 1 ; INC LR9 1 ; BLT.S LR4 {{ cr.lanes }} no_wrap ;;
    SET LR4 CR0 ; INC LR14 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.width }} pixel ;;
    ADD LR15 LR15 {{ cr.batch_stride }} ; INC LR12 1 ; BLT.S LR12 LR13 batch ;;
    HALT ;;
