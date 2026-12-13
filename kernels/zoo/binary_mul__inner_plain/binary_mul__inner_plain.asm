    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    SET LR5 CR0 ;;
batch:
    SET LR2 LR4 ; SET LR8 CR0 ;;
channel:
    SET LR3 LR2 ; SET LR9 CR0 ;;
    DEC LR3 1 ;;
height:
    SET LR10 CR1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.chunks }} CR1 last_chunk ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR10 1 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR10 {{ cr.chunks }} chunk ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR9 1 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BLT.S LR9 {{ cr.height_end }} height ;;
    ADD LR2 LR2 LR6 ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_end }} channel ;;
    ADD LR4 LR4 LR7 ; INC LR5 1 ; BLT.S LR5 {{ cr.batch_end }} batch ;;
    HALT ;;
