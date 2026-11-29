    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR2 LR0 CR1 ;;
column:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    INC LR3 1 ;;
channel:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; BEQ LR5 {{ cr.inner_last }} next_column ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
    B scale ;;
next_column:
    INC LR6 1 ; BLT.S LR6 {{ cr.last_width }} column ;;
    HALT ;;
