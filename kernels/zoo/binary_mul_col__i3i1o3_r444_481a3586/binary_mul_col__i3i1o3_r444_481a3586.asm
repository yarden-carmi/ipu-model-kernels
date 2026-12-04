    SET LR0 CR0 ; SUB LR1 LR0 CR1 ; SET LR7 CR0 ;;
height:
    SET LR2 CR0 ; SET LR4 CR0 ; SUB LR3 LR0 CR1 ;;
scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} next_height ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
    B scale ;;
next_height:
    INC LR7 1 ; BLT.S LR7 {{ cr.height_end }} height ;;
    HALT ;;
