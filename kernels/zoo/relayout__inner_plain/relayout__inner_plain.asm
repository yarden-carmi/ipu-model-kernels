{# The two adjacent kernels require different lane axes. #}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR3 127 ; INC LR15 126 ; DEC LR9 1 ;;
plane:
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
column:
    ADD LR8 LR10 LR6 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR8 {{cr.in0}} ;;
pixel:
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR2 {{cr.one}}.L ; INC LR2 1 ; ADD LR8 LR8 {{cr.stride}} ; INC LR1 1 ; LD.MULT R0 LR8 {{cr.in0}} ; BLT.S LR2 LR15 not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
not_full:
    BLT.S LR1 {{cr.pixels}} pixel ;;
{% if in0_d2 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ;;
{% endif %}
    INC LR7 1 ; INC LR14 1 ; BLT.S LR7 LR3 lane_ok ;;
    SET LR7 CR0 ; INC LR6 1 ;;
lane_ok:
    BLT.S LR14 {{cr.cols}} column ;;
    ADD LR10 LR10 {{cr.planestride}} ; INC LR12 1 ; BLT.S LR12 {{cr.planes}} plane ;;
    HALT ;;
