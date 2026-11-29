    INC LR2 128 ;;
channel:
    SET LR4 LR5 ; SET LR3 CR0 ;;
block:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.in0_d1 }} ; INC LR3 1 ; SET LR6 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; BLT.S LR3 {{ cr.blocks }} block ;;
    INC LR5 1 ; BLT.S LR1 {{ cr.rows }} channel ;;
    HALT ;;
