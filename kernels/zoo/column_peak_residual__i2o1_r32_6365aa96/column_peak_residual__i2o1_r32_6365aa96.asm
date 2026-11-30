# Incomplete baseline: column maximum only; the log-sum correction is missing.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
tile:
    SET LR0 LR1 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    INC LR2 1 ;;
    BEQ LR2 {{ cr.rows }} store ;;
row:
    ADD LR0 LR0 {{ cr.chunks }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
store:
    INC LR1 1 ;;
    BEQ LR1 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
