    SET LR1 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR5 CR0 ;;
channel:
    SET LR4 CR0 ; SUB LR2 LR3 {{ cr.channels }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR2 LR2 {{ cr.channels }} ; INC LR1 1 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ cr.height }} row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR2 LR2 {{ cr.channels }} ; INC LR1 1 ;;
    INC LR3 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_channel }} channel ;;
    ADD LR3 LR3 {{ cr.batch_skip }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
