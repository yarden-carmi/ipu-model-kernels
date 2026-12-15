{% if in0_d2 == 1 and in0_d3 == 1 %}
{# Keep each channel block resident while emitting its scalar output rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
scalar_batch:
    SET LR3 LR2 ; SET LR11 CR0 ; SET LR9 CR0 ;;
    LD.MULT R0 LR3 {{cr.in0}} ;;
scalar_channel:
    MULT.EE LR11 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ;;
    ACTIVATE.QUANTIZE identity {{cr.one}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    INC.MODP2 LR11 CR1 7 ; INC LR9 1 ;;
    BGE.S LR9 {{cr.channel}} scalar_batch_done ;;
    BNE LR11 CR0 scalar_channel ;;
    INC LR3 1 ;;
    LD.MULT R0 LR3 {{cr.in0}} ; B scalar_channel ;;
scalar_batch_done:
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} scalar_batch ;;
    HALT ;;
{% else %}
{# Gather each width position from a packed channel/height input row. #}
{% macro gather(label, count, bound, ds) %}
    SUB LR6 LR5 {{cr.step}} ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; DEC LR7 1 ;;
{% if count > 1 %}
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.step}} ; INC LR7 1 ; BLT.S LR7 {{bound}} {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR11 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR4 LR3 ; SET LR14 LR3 ; SET LR12 LR11 ;;
    SET LR8 CR0 ; SET LR13 CR0 ;;
height:
    SET LR5 LR4 ;;
{% if in0_d3 // 128 %}
    SET LR15 CR0 ;;
full_chunk:
    {{gather('full_pixel', 128, cr.bounds ~ '.L', cr.one ~ '.H')}}
    ADD LR5 LR6 {{cr.step}} ; INC LR15 1 ; BLT.S LR15 {{cr.fullchunks}} full_chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{gather('tail_pixel', in0_d3 % 128, cr.bounds ~ '.H', cr.tail ~ '.L')}}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.height}} next_height ;;
    B height_done ;;
next_height:
    INC LR4 {{in0_d1 // 128}} ; INC LR12 {{in0_d1 % 128}} ; INC LR13 1 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR12 LR6 no_lane_carry ;;
    DEC LR12 128 ; INC LR4 1 ;;
no_lane_carry:
    SET LR6 CR0 ;;
    INC LR6 8 ;;
    BLT.S LR13 LR6 height ;;
    ADD LR14 LR14 {{cr.groupstep}} ; SET LR12 LR11 ;;
    SET LR4 LR14 ;;
    SET LR13 CR0 ; B height ;;
height_done:
    INC.MODP2 LR11 CR1 7 ; INC LR9 1 ;;
    BNE LR11 CR0 no_channel_carry ;;
    INC LR3 1 ;;
no_channel_carry:
    BLT.S LR9 {{cr.channel}} channel ;;
    ADD LR2 LR2 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batchlimit}} batch ;;
    HALT ;;
{% endif %}
