{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% if k == 2 and padding == 0 and stride == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
fast_batch:
    SET LR3 CR0 ; SET LR4 LR1 ;;
fast_row:
    SET LR15 CR0 ; SET LR14 CR0 ;;
fast_column:
    SET LR11 CR0 ; SET LR8 LR4 ; SET LR6 LR14 ;;
{% if in0_d3 > 128 %}
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR6 LR13 fast_lane ;;
    DEC LR6 128 ; INC LR8 1 ;;
fast_lane:
{% endif %}
    SET LR7 LR6 ; SET LR10 LR8 ; SET LR13 CR0 ;;
    INC LR7 1 ; INC LR10 {{ (in0_d3 + 127) // 128 }} ;;
    LD.MULT R0 LR8 {{cr.in0}} ;;
{# The producer's width lanes require a channel gather for the output layout. #}
fast_channel:
    MULT.EE LR6 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX.FIRST LR5 {{one}} ; SET LR5 LR11 ;;
    MULT.EE LR7 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX LR5 {{one}} ; LD.MULT R0 LR10 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX LR5 {{one}} ; ADD LR8 LR8 {{cr.plane}} ; ADD LR10 LR10 {{cr.plane}} ; BGE.S LR5 {{lr.last_channel}} fast_last ;;
    MULT.EE LR7 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX LR5 {{one}} ; INC LR11 1 ; LD.MULT R0 LR8 {{cr.in0}} ; B fast_channel ;;
fast_last:
    MULT.EE LR7 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX LR5 {{one}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR15 1 ; INC LR14 2 ;;
    BLT.S LR15 {{cr.cols}} fast_column ;;
    INC LR3 1 ; INC LR4 {{2 * ((in0_d3 + 127) // 128)}} ;;
    BLT.S LR3 {{cr.rows}} fast_row ;;
    INC LR0 1 ; ADD LR1 LR1 {{cr.batch}} ;;
    BLT.S LR0 {{cr.batches}} fast_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ;;
{% if padding %}    DEC LR4 {{ padding }} ;;{% endif %}
row:
    SET LR15 CR0 ; SET LR14 CR0 ;;
{% if padding %}    DEC LR14 {{ padding }} ;;{% endif %}
column:
    SET LR5 CR0 ; SET LR8 LR1 ;;
{% for i in range((in0_d3 + 127) // 128) %}    ADD LR8 LR8 LR4 ;;{% endfor %}
channel:
    SET LR6 LR4 ; SET LR7 LR8 ; SET LR9 CR0 ;;
{% for y in range(k) %}
    BLT.S LR6 CR0 skip_y_{{y}} ;;
    BGE.S LR6 {{cr.height}} skip_y_{{y}} ;;
    SET LR10 LR14 ;;
{% for x in range(k) %}
    BLT.S LR10 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR10 {{cr.width}} skip_{{y}}_{{x}} ;;
    SET LR11 LR7 ; SET LR12 LR10 ;;
{% if in0_d3 > 128 %}
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR12 LR13 lane_{{y}}_{{x}} ;;
    DEC LR12 128 ; INC LR11 1 ;;
lane_{{y}}_{{x}}:
{% endif %}
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR13 CR0 ; BNZ LR9 more_{{y}}_{{x}} ;;
    MULT.EE LR12 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX.FIRST LR5 {{one}} ; SET LR9 CR1 ; B skip_{{y}}_{{x}} ;;
more_{{y}}_{{x}}:
    MULT.EE LR12 CR1 0 LR13 {{full}} {{q}} ; AGG.MAX LR5 {{one}} ;;
skip_{{y}}_{{x}}:
{% if not loop.last %}    INC LR10 1 ;;{% else %}    SET LR10 LR10 ;;{% endif %}
{% endfor %}
skip_y_{{y}}:
{% if not loop.last %}    INC LR6 1 ; INC LR7 {{ (in0_d3 + 127) // 128 }} ;;{% endif %}
{% endfor %}
    ADD LR8 LR8 {{cr.plane}} ; INC LR5 1 ;;
    BEQ LR5 {{cr.channels}} channel_tail ;;
    INC.MODP2 LR13 LR5 7 ; BNZ LR13 channel ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; B channel ;;
channel_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR15 1 ; INC LR14 {{stride}} ;;
    BLT.S LR15 {{cr.cols}} column ;;
    INC LR3 1 ; INC LR4 {{stride}} ;;
    BLT.S LR3 {{cr.rows}} row ;;
    INC LR0 1 ; ADD LR1 LR1 {{cr.batch}} ;;
    BLT.S LR0 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
