    SET LR0 CR0 ; SET LR1 CR0 ;;
block:
    SET LR2 LR1 ; SET LR3 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    ADD LR2 LR2 {{ cr.blocks }} ;;
    BEQ LR3 {{ cr.n }} single ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; BEQ LR3 {{ cr.nm1 }} store ;;
    ADD LR2 LR2 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    BEQ CR0 CR0 loop ;;
single:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    BEQ LR1 {{ cr.last }} final ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BEQ CR0 CR0 block ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
