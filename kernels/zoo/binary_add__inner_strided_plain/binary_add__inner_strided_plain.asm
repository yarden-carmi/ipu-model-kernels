    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
channel:
    SET LR4 LR1 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    ADD LR7 LR5 {{ cr.height }} ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    DEC LR7 1 ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR6 {{ cr.row_limit }} row ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.double_height }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.channel_limit }} channel ;;
    HALT ;;
