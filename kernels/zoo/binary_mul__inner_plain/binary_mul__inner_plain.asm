    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    BEQ {{ cr.chunks }} CR1 stream_setup ;;
group:
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B chunk ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
stream_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} stream_single ;;
    DEC LR1 1 ;;
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} stream ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
stream_single:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
