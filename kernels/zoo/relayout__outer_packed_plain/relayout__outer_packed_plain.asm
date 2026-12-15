{# Gather consecutive pixels from the two slots of each packed input row. #}
{% macro pair(next=true, limit='', label='') %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; LD.MULT R0 LR10 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; ADD LR10 LR10 {{cr.chunks}} {% if next %}; LD.MULT R0 LR6 {{cr.in0}}{% endif %} {% if label %}; BLT.S LR7 {{limit}} {{label}}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 CR0 ;;
    DEC LR1 1 ;;
batch:
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
channel:
    SET LR5 LR4 ; SET LR8 LR3 ;;
    INC.MODP2 LR5 {{cr.odd_lane}} 7 ; ADD LR8 LR8 LR12 ;;
    ADD LR9 LR8 {{cr.odd_chunk}} ;;
    BLT.S LR5 LR4 odd_carry ;;
    BEQ CR0 CR0 odd_ready ;;
odd_carry:
    INC LR9 1 ;;
odd_ready:
    SET LR11 CR1 ;;
row:
    SET LR6 LR8 ; SET LR10 LR9 ;;
{% if in0_d3 // 128 > 0 %}
{% if in0_d3 // 128 > 1 %}
    SET LR15 CR0 ;;
{% for bit in range((in0_d3 // 128).bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD LR15 LR15 LR15 ;;{% endif %}
{% if ((in0_d3 // 128) // (2**bit)) % 2 %}    INC LR15 1 ;;{% endif %}
{% endfor %}
block:
{% endif %}
    SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
pixel:
    {{pair(true, cr.full ~ '.H', 'pixel')}}
    {{pair(false)}}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 {% if in0_d3 // 128 > 1 %}; DEC LR15 1{% endif %} ;;
{% if in0_d3 // 128 > 1 %}
    BNE LR15 CR0 block ;;
{% endif %}
{% endif %}
{% if in0_d3 % 128 > 0 %}
    SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR7 1 ;;
{% if (in0_d3 % 128) // 2 > 1 %}
tail_pixel:
    {{pair(true, cr.tail_ds ~ '.H', 'tail_pixel')}}
{% endif %}
{% if (in0_d3 % 128) // 2 > 0 %}
    {{pair(in0_d3 % 2 != 0)}}
{% endif %}
{% if in0_d3 % 2 %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
    ADD LR8 LR8 {{cr.row_step}} ; ADD LR9 LR9 {{cr.row_step}} ; INC LR11 1 ; BLT.S LR11 {{cr.height}} row ;;
    INC.MODP2 LR4 CR1 7 ; INC LR13 1 ;;
    BNE LR4 CR0 channel_next ;;
    INC LR12 1 ;;
channel_next:
    BLT.S LR13 {{cr.channels}} channel ;;
    ADD LR3 LR3 {{cr.batch_step}} ; INC LR2 1 ; BLT.S LR2 {{lr.batches}} batch ;;
    HALT ;;
