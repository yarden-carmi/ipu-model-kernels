    SET LR0 CR0 ; SET LR5 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ;;
width:
    SUB LR2 LR0 CR1 ; SUB LR3 LR0 CR1 ; SET LR4 CR0 ;;
scale:
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
channel:
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} next_width ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
    B scale ;;
next_width:
    BEQ LR5 {{ cr.width_end }} done ; INC LR5 1 ;;
    B width ;;
done:
    HALT ;;
