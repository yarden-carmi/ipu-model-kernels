# Baseline: reduce the input to a columnwise maximum. This is not yet logsumexp.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR2 CR0 ;;
chunk:
    ADD LR3 LR1 LR2 ; SET LR4 CR1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    BEQ LR4 {{ cr.length }} reduced ;;
reduce:
    ADD LR3 LR3 {{ cr.chunks }} ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.length }} reduce ;;
reduced:
    INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; ADD LR1 LR3 CR1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d0 }} batch ;;
    HALT ;;
