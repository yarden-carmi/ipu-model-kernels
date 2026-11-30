# Partial implementation: maximum only; residual log-sum-exp remains to be implemented.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ;;
row:
    SET LR3 CR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    BEQ LR3 {{ cr.chunks }} first_last ;;
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR2 {{ cr.ds_pair }}.H ;;
    INC LR0 1 ; B chunk ;;
first_last:
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR2 {{ cr.ds_pair }}.L ;;
    INC LR0 1 ; B row_done ;;
chunk:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last_chunk ;;
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; AGG.MAX LR2 {{ cr.ds_pair }}.H ;;
    INC LR0 1 ; B chunk ;;
last_chunk:
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR2 {{ cr.ds_pair }}.L ;;
    INC LR0 1 ;;
row_done:
    INC LR1 1 ; INC LR2 1 ;;
    BEQ LR1 {{ cr.rows }} final ;;
    BLT.S LR2 {{ cr.lanes }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR2 CR0 ; B row ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
