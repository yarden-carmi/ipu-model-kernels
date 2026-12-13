    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ; INC LR15 126 ; INC LR14 127 ;;
batch:
    SET LR12 CR0 ; SET LR11 LR10 ;;
yloop:
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR4 LR11 ;;
xloop:
    {% if in0_d1 <= 32 %}
    SET LR1 LR4 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {% for channel in range(in0_d1) %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L {% if not loop.last %}; ADD LR1 LR1 {{cr.planestride}}{% endif %} ; INC LR5 1 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% else %}
    SET LR1 LR4 ; SET LR6 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
channel_loop:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.planestride}} ; INC LR6 1 ; INC LR5 1 ; BLT.S LR5 LR15 channel_keep ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
channel_keep:
    BLT.S LR6 {{cr.chlast}} channel_loop ;;
    {% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% endif %}
    INC LR7 1 ; INC LR9 1 ; BLT.S LR7 LR14 lane_ok ;;
    SET LR7 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.xlast}} xloop ;;
    ADD LR11 LR11 {{cr.rowstride}} ; INC LR12 1 ; BLT.S LR12 {{cr.ylast}} yloop ;;
    ADD LR10 LR10 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
