    LD.MULT.CYCLIC LR0 {{ cr.factor }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR1 CR0 ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
