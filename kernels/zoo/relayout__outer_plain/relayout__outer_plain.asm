{# The neighbours require different lane axes, so gather from input rows. #}
{% if in0_d3 > 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; DEC LR2 1 ;;
    INC LR10 128 ;;
wide_plane:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR4 LR1 ;;
    SET LR8 CR0 ; SET LR11 CR0 ;;
wide_row:
    SET LR6 LR4 ; SET LR7 CR0 ;;
wide_column:
    LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ;;
    INC LR8 1 ; INC LR7 1 ; ADD LR6 LR6 {{cr.chunks}} ;;
    BNE LR8 LR10 wide_no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR8 CR0 ;;
wide_no_store:
    BLT.S LR7 {{cr.w}} wide_column ;;
    INC LR3 1 ; INC.MODP2 LR5 CR1 7 ; INC.MODP2 LR11 CR1 1 ;;
    BNE LR5 CR0 wide_same_chunk ;;
    INC LR4 1 ;;
wide_same_chunk:
{% if in0_d3 < 128 %}
    BNE LR11 CR0 wide_not_pair ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_output}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR8 CR0 ;;
wide_not_pair:
{% endif %}
    BLT.S LR3 {{cr.h}} wide_row ;;
{% if in0_d2 % 2 and in0_d3 < 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_output}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR1 LR1 {{cr.plane_rows}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.planes}} wide_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR4 LR1 ;;
    SUB LR8 LR0 CR1 ; SET LR11 CR0 ;;
row:
    SET LR6 LR4 ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% if in0_d3 > 1 %}
column:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ADD LR6 LR6 {{cr.chunks}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR7 {{cr.wm1}} column ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ;;
    INC LR3 1 ; INC.MODP2 LR5 CR1 7 ; INC.MODP2 LR11 CR1 1 ;;
    BNE LR5 CR0 same_chunk ;;
    INC LR4 1 ;;
same_chunk:
    BNE LR11 CR0 not_pair ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_output}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SUB LR8 LR0 CR1 ;;
not_pair:
    BLT.S LR3 {{cr.h}} row ;;
{% if in0_d2 % 2 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_output}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR1 LR1 {{cr.plane_rows}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.planes}} plane ;;
    HALT ;;
{% endif %}
