    SET LR0 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.scale }} ; SET LR1 CR0 ;;
group:
    SET LR3 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; DEC LR1 1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_last }} chunk ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.group_last }} group ;;
    HALT ;;
