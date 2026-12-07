    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows_per_item }} full ;;
    MULT.RC.VS LR2 0 LR2 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.items }} outer ;;
    HALT ;;
full:
    MULT.RC.VS LR2 0 LR2 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR3 {{ cr.rows_per_item }} inner ;;
    HALT ;;
