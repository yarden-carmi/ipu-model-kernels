{% if in0_d1 > 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% endif %}
plane:
    SET LR5 CR0 ; SET LR6 LR3 ;;
row:
    SET LR8 CR0 ; SET LR9 LR6 ;;
    LD.MULT R0 LR9 {{cr.in0}} ; DEC LR8 1 ;;
{% if in0_d1 > 1 %}
gather:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; ADD LR9 LR9 {{cr.pixel_stride}} ; LD.MULT R0 LR9 {{cr.in0}} ; INC LR8 1 ; BLT.S LR8 {{cr.full_bound}} gather ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
    INC.MODP2 LR5 CR1 7 ; INC LR4 1 ;;
    BNE LR5 CR0 nocarry ;;
    INC LR6 1 ;;
nocarry:
    BLT.S LR4 {{cr.full_chunks}} row ;;
    ADD LR3 LR3 {{cr.last_batch}} ; INC LR2 1 ; SET LR4 CR0 ;;
    BLT.S LR2 {{cr.full_groups}} plane ;;
    HALT ;;
