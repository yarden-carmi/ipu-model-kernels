    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR15 CR0 last ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR2 LR15 loop ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.out_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
