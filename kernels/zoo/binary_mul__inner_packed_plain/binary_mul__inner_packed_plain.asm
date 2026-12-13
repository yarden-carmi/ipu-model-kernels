    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR10 CR0 ;;
    INC LR2 128 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
    SET LR3 LR2 ;;
    INC LR3 128 ;;
plane:
    SET LR6 CR0 ;;
row:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; INC LR6 1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; INC LR10 1 ; BLT.S LR6 {{ cr.plane_rows }} row ;;
    BLT.S LR10 {{ cr.total_rows }} plane ;;
    HALT ;;
