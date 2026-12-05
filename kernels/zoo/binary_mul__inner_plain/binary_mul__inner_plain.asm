    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ;;
group:
    SET LR3 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR3 {{ cr.chunk_limit }} chunk ;;
tail:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR2 {{ cr.group_limit }} group ;;
    HALT ;;
