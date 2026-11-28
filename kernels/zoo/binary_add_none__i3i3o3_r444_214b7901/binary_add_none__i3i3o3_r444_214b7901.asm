    INC LR2 128 ;;
batch:
    SET LR4 CR0 ;;
channel:
    ADD LR3 LR7 LR4 ; SET LR6 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR3 LR3 {{ cr.out0_d1 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR6 1 ;;
    INC LR1 1 ; BLT.S LR6 {{ cr.out0_d2 }} row ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d1 }} channel ;;
    ADD LR7 LR7 {{ cr.plane }} ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d0 }} batch ;;
    HALT ;;
