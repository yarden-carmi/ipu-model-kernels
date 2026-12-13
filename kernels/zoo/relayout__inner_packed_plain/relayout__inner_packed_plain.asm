    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR3 LR10 ; SET LR4 CR0 ; SET LR8 CR0 ;;
width:
    SET LR1 LR3 ; SET LR5 LR4 ; SET LR6 CR0 ;;
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
item:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; INC LR9 1 ; ADD LR1 LR1 {{cr.step}} ;;
{% if in0_d2 % 128 %}
    ADD LR5 LR5 {{cr.rem}} ;;
    BLT.S LR5 LR12 lane_ok ;;
    INC LR1 1 ; DEC LR5 128 ;;
lane_ok:
{% endif %}
    BLT.S LR9 LR11 not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
not_full:
    INC LR6 1 ; BLT.S LR6 {{cr.items}} item ;;
{% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR4 1 ; INC LR8 1 ; BLT.S LR4 LR11 width_continue ;;
    SET LR4 CR0 ; INC LR3 1 ;;
width_continue:
    BLT.S LR8 {{cr.width}} width ;;
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
