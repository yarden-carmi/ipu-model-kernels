{# Both neighbours use the same rows and lane axis. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    DEC LR2 1 ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2{% if in0_d0 * in0_d1 * in0_d2 > 1 %} ; BLT.S LR2 {{cr.row_bound}} row{% endif %} ;;
    HALT ;;
