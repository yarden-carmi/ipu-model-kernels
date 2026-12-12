    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR4 LR1 ;;
row:
    SUB LR8 LR0 CR1 ; SET LR6 LR4 ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% if in0_d3 > 1 %}
column:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ADD LR6 LR6 {{cr.chunks}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR7 {{cr.wm1}} column ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_output}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 same_chunk ;;
    INC LR4 1 ;;
same_chunk:
    BLT.S LR3 {{cr.h}} row ;;
    ADD LR1 LR1 {{cr.plane_rows}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.planes}} plane ;;
    HALT ;;
