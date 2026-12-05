    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR4 CR0 ;;
    INC LR2 128 ;;
block:
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR0 ; SET LR3 LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR5 LR3 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR3 LR3 {{ cr.blocks }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR3 {{ cr.total_rows }} row ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} block ;;
    HALT ;;
