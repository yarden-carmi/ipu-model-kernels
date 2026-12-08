    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
outer:
    SET LR4 CR0 ;;
inner:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.chunks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BEQ CR0 CR0 next ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
    INC LR1 1 ;;
    BLT.S LR4 {{ cr.chunks }} inner ;;
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
