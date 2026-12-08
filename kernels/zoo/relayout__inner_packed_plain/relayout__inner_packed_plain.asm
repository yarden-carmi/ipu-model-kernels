    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
group:
    SET LR2 CR0 ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ LR2 {{ cr.last_valid }} last ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ; BEQ LR0 CR0 loop ;;
last:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BEQ LR2 {{ cr.last_group_row }} next ;;
padding:
    INC LR1 1 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR2 {{ cr.last_group_row }} padding ;;
next:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group ;;
    HALT ;;
