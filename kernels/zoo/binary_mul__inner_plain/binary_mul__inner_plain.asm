    SET LR14 CR0 ; SET LR15 CR0 ; SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR0 LR1 ; SET LR6 LR2 ;;
height:
    SET LR11 CR0 ; SET LR14 CR0 ;;
chunk:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
gather:
    {% if out0_d2 == 197 %}
    MULT.EE LR4 {{cr.nx_scale}} 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR12 {{cr.one}}.L ; INC LR11 1 ; INC.MODP2 LR15 CR1 7 ; ADD LR0 LR0 {{cr.ic}} ; BEQ LR11 LR10 store_tail ;;
    {% elif out0_d2 == 256 %}
    MULT.EE LR4 {{cr.fp_hi}} 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR12 {{cr.one}}.L ;;
    MULT.EE LR4 {{cr.fp_neg}} 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; AGG.SUM LR12 {{cr.one}}.L ;;
    MULT.EE LR4 {{cr.nx_scale}} 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; AGG.SUM LR12 {{cr.one}}.L ; INC LR11 1 ; INC.MODP2 LR15 CR1 7 ; ADD LR0 LR0 {{cr.ic}} ; BEQ LR11 LR10 store_tail ;;
    {% else %}
    MULT.VE LR14 CR1 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD12 7 ; INC LR11 1 ; INC.MODP2 LR15 CR1 7 ; ADD LR0 LR0 {{cr.ic}} ; BEQ LR11 LR10 store_tail ;;
    {% endif %}
    ADDBI LRD12 1 ; LD.MULT R0 LR0 {{cr.in0}} ; BNE LR15 CR0 gather ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.H {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ; B chunk ;;
store_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ;;
    SUB LR6 LR6 {{cr.oc}} ;;
    ADD LR6 LR6 {{cr.out_step}} ;;
    ADD LR2 LR2 {{cr.out_step}} ; INC LR3 1 ; ADDBI LRD4 1 ;;
    BLT.S LR3 LR8 next_channel ;;
    B batch_end ;;
next_channel:
    SET LR14 LR3 ;;
    INC.MODP2 LR14 CR0 7 ;;
    BNE LR14 CR0 channel ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR1 1 ; B channel ;;
batch_end:
    SUB LR2 LR2 LR7 ;;
    ADD LR1 LR1 {{cr.in_plane}} ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
