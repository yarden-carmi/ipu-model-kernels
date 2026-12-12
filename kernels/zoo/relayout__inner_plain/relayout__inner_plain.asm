{# Gather directly from the input rows, loading one channel ahead. #}
{% macro copy(first=false) %}
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L ; {% if first %}SET LR13 CR0{% else %}INC LR13 1{% endif %}
{%- endmacro %}
{% macro columns(tag, width, channels, mask, repeat=false) %}
    SET LR11 CR0 ; SET LR14 CR0 ; SET LR9 CR0 ;;
    INC LR11 {{ width - 1 }}{% if channels >= 3 %} ; INC LR14 {{ channels - 3 }}{% elif channels == 2 %} ; DEC LR14 1{% endif %} ;;
{{ tag }}_tile:
{% if 2 <= channels <= 32 %}
    SET LR10 CR0 ; SET LR12 LR7 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR10 1 ;;
{{ tag }}_pixel:
{% for channel in range(channels) %}
    {{ copy(loop.first) }}{% if loop.last %} ; SET LR12 LR7 ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.dst_stride }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S LR10 LR11 {{ tag }}_pixel{% else %} ; ADD LR12 LR12 {{ cr.src_stride }} ; LD.MULT R0 LR12 {{ cr.in0 }}{% if loop.first %} ; INC LR10 1{% endif %}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{{ tag }}_pixel:
    SET LR12 LR7 ; SET LR13 CR0 ; INC LR10 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    DEC LR13 1 ;;
{% if channels > 1 %}
{{ tag }}_channel:
    {{ copy() }} ; ADD LR12 LR12 {{ cr.src_stride }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR13 LR14 {{ tag }}_channel ;;
{% endif %}
    {{ copy() }} ; ADD LR8 LR8 {{ cr.dst_stride }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S LR10 LR11 {{ tag }}_pixel ;;
{% endif %}
    INC LR7 1{% if repeat %} ; INC LR9 1 ; BLT.S LR9 LR15 {{ tag }}_tile{% endif %} ;;
{% endmacro %}
{% macro channel_tile(tag, channels, mask) %}
    SET LR7 LR4 ; SUB LR8 LR5 {{ cr.dst_stride }} ;;
{% if in0_d2 // 128 %}
    {{ columns(tag ~ '_full', 128, channels, mask, in0_d2 // 128 > 1) }}
{% endif %}
{% if in0_d2 % 128 %}
    {{ columns(tag ~ '_tail', in0_d2 % 128, channels, mask) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
{% for step in range((in0_d2 // 128 + 253) // 255) %}
    INC LR15 {{ [255, in0_d2 // 128 - 1 - step * 255] | min }} ;;
{% endfor %}
batch:
    SET LR4 LR2 ; SET LR5 LR3 ; SET LR6 CR0 ;;
{% if in0_d1 // 128 %}
channel_tile_full:
    {{ channel_tile('full', 128, cr.full) }}
    ADD LR4 LR4 {{ cr.src_tile }} ; INC LR5 1 ; INC LR6 1 ;;
{% if in0_d1 // 128 > 1 %}
    BLT.S LR6 {{ cr.channel_tiles }} channel_tile_full ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ channel_tile('tail', in0_d1 % 128, cr.tail) }}
{% endif %}
    ADD LR2 LR2 {{ cr.src_batch }} ; ADD LR3 LR3 {{ cr.dst_batch }} ; INC LR1 1 ; BLT.S LR1 {{ cr.batch_limit }} batch ;;
    HALT ;;
