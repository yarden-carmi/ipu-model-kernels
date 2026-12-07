    SET LR1 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR5 CR0 ;;
channel:
    SET LR2 LR3 ; SET LR7 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR4 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.channels }} ; INC LR7 1 ; BLT.S LR7 {{ cr.last_row }} row ;;
    INC LR3 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_channel }} channel ;;
    ADD LR3 LR3 {{ cr.plane }} ; INC LR6 1 ;;
    SUB LR3 LR3 {{ cr.channels }} ; BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
