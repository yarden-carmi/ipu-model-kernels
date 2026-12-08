    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B inner ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} outer ;;
    HALT ;;
