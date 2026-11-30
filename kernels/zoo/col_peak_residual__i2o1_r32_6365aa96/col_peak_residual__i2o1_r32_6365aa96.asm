# Preliminary columnwise maximum; the logsumexp residual is not implemented.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
chunk:
    SET LR2 LR1 ; SET LR3 CR1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    BEQ LR3 {{ cr.rows }} reduced ;;
reduce:
    ADD LR2 LR2 {{ cr.chunks }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} reduce ;;
reduced:
    INC LR1 1 ;;
    BEQ LR1 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
