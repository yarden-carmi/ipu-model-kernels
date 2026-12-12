    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{cr.oc}} CR1 row ;;
    SET LR4 CR0 ; SET LR5 {{cr.rows}} ;;
    DEC LR4 1 ; DEC LR5 1 ;;
fast:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 {{cr.fp_hi}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{cr.fp_lo}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.SUB ;;
    MULT.VE LR0 {{cr.nx_scale}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; INC LR1 1 ; BLT.S LR1 LR5 fast ;;
    HALT ;;
row:
    SET LR3 CR1 ;;
chunk:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    BEQ LR3 {{cr.oc}} tail ;;
    MULT.VE LR0 {{cr.fp_hi}} 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{cr.fp_lo}} 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.SUB ;;
    MULT.VE LR0 {{cr.nx_scale}} 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; B chunk ;;
tail:
    MULT.VE LR0 {{cr.fp_hi}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{cr.fp_lo}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.SUB ;;
    MULT.VE LR0 {{cr.nx_scale}} 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{cr.rows}} row ;;
    HALT ;;
