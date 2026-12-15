{# Transpose the packed N/H input into W-lane output rows. #}
{% macro gather(label, count, ds) %}
    SUB LR6 LR5 {{cr.w_step}} ; SET LR7 CR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.w_step}} ;;
{% if count > 1 %}
{{label}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.w_step}} ; INC LR7 1 ; BLT.S LR7 {{lr.pixel_limit}} {{label}} ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR15 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR4 LR3 ; SET LR9 CR0 ;;
channel:
    SET LR13 LR4 ; SET LR11 LR2 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
height:
    SET LR5 LR13 ;;
{% if in0_d3 // 128 %}
    SET LR14 CR0 ;;
    INC LR14 {{in0_d3 // 128 - 1}} ;;
full_chunk:
    SET LR15 CR0 ;;
    INC LR15 125 ;;
    {{gather('full_pixel', 128, cr.full)}}
    ADD LR5 LR6 {{cr.w_step}} ; DEC LR14 1 ; BNE LR14 CR0 full_chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    SET LR15 CR0 ;;
{% if in0_d3 % 128 >= 3 %}    INC LR15 {{in0_d3 % 128 - 3}} ;;
{% else %}    DEC LR15 {{3 - in0_d3 % 128}} ;;
{% endif %}
    {{gather('tail_pixel', in0_d3 % 128, cr.tail)}}
{% endif %}
    INC LR15 64 ; INC LR8 1 ; INC LR12 1 ; BLT.S LR8 {{cr.height_limit}} height_advance ;;
    ADD LR4 LR4 {{cr.channel_step}} ; INC LR9 1 ; BLT.S LR9 {{cr.channel_limit}} channel ;;
    INC.MODP2 LR2 CR1 7 ; INC LR10 1 ;;
    BNE LR2 CR0 no_n_carry ;;
    INC LR3 1 ;;
no_n_carry:
    BLT.S LR10 {{cr.batch_limit}} batch ;;
    HALT ;;
height_advance:
    BLT.S LR12 LR15 within_group ;;
    SET LR12 CR0 ; SET LR11 LR2 ; ADD LR4 LR4 {{cr.group_step}} ;;
    SET LR13 LR4 ; BEQ CR0 CR0 height ;;
within_group:
    INC LR13 {{in0_d0 // 128}} ; INC.MODP2 LR11 {{cr.lane_step}} 7 ;;
    BLT.S LR11 {{cr.lane_step}} lane_carry ;;
    BEQ CR0 CR0 height ;;
lane_carry:
    INC LR13 1 ; BEQ CR0 CR0 height ;;
