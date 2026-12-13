    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ; BEQ {{ cr.input_chunks }} CR1 fast ;;
group:
    SET LR3 CR1 ;;
    BEQ {{ cr.input_chunks }} CR1 tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.input_chunks }} chunk ;;
tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
fast:
    DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR15 CR0 fast_last ;;
fast_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR2 LR15 fast_loop ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
