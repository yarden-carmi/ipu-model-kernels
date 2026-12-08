    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
group:
    SET LR4 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR3 {{ cr.last_group }} tail_group ;;
    BEQ LR4 {{ cr.last_chunk }} group_tail ;;
full:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ LR0 CR0 next ;;
group_tail:
    ACTIVATE.QUANTIZE identity {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ LR0 CR0 next ;;
tail_group:
    BLT.S LR4 {{ cr.tail_chunk }} full ;;
    BEQ LR4 {{ cr.tail_chunk }} tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ LR0 CR0 next ;;
tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
    INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_chunk }} chunk ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group ;;
    SET LR3 CR0 ; INC LR2 1 ; BLT.S LR2 {{ cr.channels }} group ;;
    HALT ;;
