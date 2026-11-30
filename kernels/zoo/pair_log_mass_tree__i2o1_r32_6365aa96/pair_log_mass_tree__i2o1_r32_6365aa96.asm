# Incomplete baseline: maximum reduction only; log-mass correction is missing.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} first_last ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.ds_pair }}.H ;;
    INC LR0 1 ; B chunk ;;
first_last:
    MULT.VE LR5 CR1 0 LR5 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.ds_pair }}.L ;;
    B next_row ;;
chunk:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} last_chunk ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.ds_pair }}.H ;;
    INC LR0 1 ; B chunk ;;
last_chunk:
    MULT.VE LR5 CR1 0 LR5 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.ds_pair }}.L ;;
next_row:
    INC LR0 1 ; INC LR1 1 ; INC LR3 1 ;;
    BEQ LR1 {{ cr.rows }} finish ;;
    BLT.S LR3 {{ cr.lanes }} row ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR3 CR0 ;;
    B row ;;
finish:
    ACTIVATE.QUANTIZE identity {{ cr.out_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
