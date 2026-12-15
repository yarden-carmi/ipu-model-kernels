{# Gather channels for each pixel of each pair of packed rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
batch:
    SET LR11 CR0 ;;
pair:
    SET LR4 CR0 ; SET LR10 CR0 ;;
pixel:
    SET LR6 LR1 ; SET LR5 LR13 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if in0_d1 > 1 %}
channel:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ; INC LR5 1 ; BLT.S LR5 {{cr.channel_limit}} channel ;;
{% else %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; INC LR10 1 ; BLT.S LR10 {{cr.pixel_limit}} pixel ;;
    INC LR1 1 ; INC LR11 1 ; BLT.S LR11 {{lr.pair_limit}} pair ;;
    ADD LR1 LR1 {{cr.batch_skip}} ; INC LR3 1 ; BLT.S LR3 {{cr.batch_limit}} batch ;;
    HALT ;;
