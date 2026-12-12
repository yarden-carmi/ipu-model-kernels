{% macro gather(limit, mask, tag, base='LR11') %}
    SET LR3 {{ base }} ; SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR4 1 ;;
{{ tag }}_gather:
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.input_channel_step }} ; INC LR4 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ tag }}_gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}
{% macro pixel(tag) %}
{% if in0_d1 > 128 %}
    SET LR11 LR8 ;;
    SET LR13 CR0 ; SET LR12 CR0 ;;
    INC LR12 126 ;;
{{ tag }}_groups:
    {{ gather('LR12', cr.one ~ '.H', tag ~ '_full') }}
    ADD LR11 LR11 {{ cr.group_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.group_last }} {{ tag }}_groups ;;
{% endif %}
    {{ gather(cr.channel_limit, cr.height_tail ~ '.L', tag ~ '_tail', 'LR11' if in0_d1 > 128 else 'LR8') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR6 1 ; SET LR10 CR0 ;;
batch:
    SET LR8 LR9 ; SET LR7 CR0 ;;
height:
{% if in0_d3 > 128 %}
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ;;
width_blocks:
    SET LR5 CR0 ;;
width_full:
    {{ pixel('full_pixel') }}
    INC LR5 1 ; BLT.S LR5 LR15 width_full ;;
    INC LR8 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.width_blocks }} width_blocks ;;
{% endif %}
    SET LR5 CR0 ;;
width_tail:
    {{ pixel('tail_pixel') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.width_last }} width_tail ;;
    INC LR8 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.column_last }} height ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR10 1 ; BLT.S LR10 {{ cr.batch_limit }} batch ;;
    HALT ;;
