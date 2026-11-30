# Incomplete baseline: maximum of each input row, without mass correction.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} first_last ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR1 {{ cr.ds_pair }}.H ;;
more:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last_chunk ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX LR1 {{ cr.ds_pair }}.H ;;
    B more ;;
last_chunk:
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR1 {{ cr.ds_pair }}.L ;;
    B row_done ;;
first_last:
    MULT.VE LR6 CR1 0 LR6 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR1 {{ cr.ds_pair }}.L ;;
row_done:
    INC LR1 1 ; INC LR2 1 ;;
    BEQ LR2 {{ cr.rows }} finish ;;
    BNE LR1 {{ cr.lanes }} row ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    SET LR1 CR0 ; INC LR4 1 ; B row ;;
finish:
    ACTIVATE.QUANTIZE identity {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
