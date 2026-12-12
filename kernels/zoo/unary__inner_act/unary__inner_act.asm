{% macro gather(count, mask, tag) %}
    SET LR2 LR11 ; SET LR5 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR5 1 ;;
{% if count > 1 %}
gather_{{tag}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR2 LR2 {{cr.plane_stride}} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR5 1 ; BLT.S LR5 {{cr.gather_limit if count == 128 else cr.tail_limit}} gather_{{tag}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ACTIVATE.QUANTIZE {{act_out0}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR5 1 ; INC LR3 1 ;;
{% endmacro %}
{% macro pixels(count, tag) %}
    SET LR4 CR0 ; SET LR7 CR0 ;;
pixels_{{tag}}:
    SET LR11 LR1 ;;
{% if in0_d1 // 128 > 0 %}
    SET LR6 CR0 ;;
groups_{{tag}}:
    {{ gather(128, cr.full, tag ~ '_full') }}
    ADD LR11 LR11 {{cr.group_stride}} ; INC LR6 1 ; BLT.S LR6 {{cr.groups_limit}} groups_{{tag}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather(in0_d1 % 128, cr.channel_tail, tag ~ '_tail') }}
{% endif %}
    INC LR4 1 ; INC LR7 1 ; BLT.S LR7 {{lr.pixel_full_limit if count == 128 else lr.pixel_tail_limit}} pixels_{{tag}} ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR0 CR0 ; DEC LR3 1 ;;
batch:
    SET LR9 CR0 ;;
height:
{% if in0_d3 // 128 > 0 %}
    SET LR10 CR0 ;;
blocks:
    {{ pixels(128, 'full') }}
    INC LR10 1 ; BLT.S LR10 {{lr.blocks_limit}} blocks ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ pixels(in0_d3 % 128, 'tail') }}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{lr.height_limit}} height ;;
    ADD LR1 LR1 {{cr.batch_skip}} ; INC LR8 1 ; BLT.S LR8 {{cr.batch_limit}} batch ;;
    HALT ;;
