    SET LR1 CR0 ; SET LR6 CR0 ;;
    SUB LR1 LR1 CR1 ;;
width:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SUB LR3 LR3 CR1 ;;
scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR5 1 ; BEQ LR5 {{ cr.inner_end }} next_width ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
    B scale ;;
next_width:
    INC LR6 1 ; BLT.S LR6 {{ cr.width }} width ;;
    HALT ;;
