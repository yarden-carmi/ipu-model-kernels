{# Input rows are [channel, batch, height, width_block]. Transpose directly
   into the channel lanes, using a one-lane reduction of a broadcast. #}
{% macro gather(label, limit, mask, size) %}
    SET LR8 LR7 ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
{% if size > 1 %}
{{ label }}:
    MULT.EE LR12 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ; INC LR8 1 {% if size > 2 %}; BLT.S LR8 {{ limit }} {{ label }}{% endif %} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ; DEC LR7 1 ; INC LR6 1 ;;
batch:
    SET LR14 LR15 ;;
    SET LR9 CR0 ; SET LR12 CR0 ;;
pixel:
    SUB LR3 LR14 {{ cr.channel_stride }} ;;
{% if in0_d1 // 128 %}
{% if in0_d1 // 128 <= 32 %}
{% for i in range(in0_d1 // 128) %}
    {{ gather('full_channel_' ~ i, cr.full_loop, cr.active, 128) }}
{% endfor %}
{% else %}
    SET LR1 CR0 ;;
chunk:
    {{ gather('full_channel', cr.full_loop, cr.active, 128) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather('tail_channel', cr.channels_limit, cr.tail_channels, in0_d1 % 128) }}
{% endif %}
    INC LR9 1 ; INC.MODP2 LR12 LR6 7 ;;
    BNE LR12 CR0 width_check ;;
    INC LR14 1 ;;
width_check:
    BLT.S LR9 {{ cr.width }} pixel ;;
    ADD LR15 LR15 {{ cr.batch_stride }} ; DEC LR10 1 ; BLT.S CR0 LR10 batch ;;
    HALT ;;
