    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.blocks }} tail ;;
    MULT.RC.VV LR2 R0 0 LR2 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B inner ;;
tail:
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d0 }} outer ;;
    HALT ;;
