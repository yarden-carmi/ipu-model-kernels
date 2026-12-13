{# Gather one column of a channel plane into output height lanes.
   Neighbor layouts require the lane-dimension transpose. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 126 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
plane:
    SET LR12 LR11 ; SET LR9 CR0 ; SET LR6 CR0 ;;
width:
    SET LR1 LR12 ; SET LR4 CR0 ; LD.MULT R0 LR12 {{cr.in0}} ;;
{% if in0_d2 >= 128 %}
full_group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
height_full:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.chunks}} ; INC LR5 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR14 height_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.groups}} full_group ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
height_tail:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.chunks}} ; INC LR5 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 {{cr.tail_limit}} height_tail ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tails}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR6 1 ; INC LR9 1 ;;
    BLT.S LR6 LR15 width_continue ;;
    SET LR6 CR0 ; INC LR12 1 ;;
width_continue:
    BLT.S LR9 {{cr.width}} width ;;
    ADD LR11 LR11 {{cr.plane}} ; INC LR10 1 ; BLT.S LR10 {{cr.channels}} plane ;;
    HALT ;;
