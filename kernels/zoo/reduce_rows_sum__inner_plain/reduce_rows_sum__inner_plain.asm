    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    INC LR0 1 ; BEQ LR3 {{ cr.chunklast }} single ;;
    MULT.RC.VE LR5 CR1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR3 1 ;;
    INC LR0 1 ; BEQ LR3 {{ cr.chunklast }} last ;;
chunks:
    MULT.RC.VE LR5 CR1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR3 1 ;;
    INC LR0 1 ; BLT.S LR3 {{ cr.chunklast }} chunks ;;
last:
    MULT.RC.VE LR5 CR1 0 LR5 {{ cr.ntail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.ntail }}.L ;;
    BEQ CR0 CR0 row_done ;;
single:
    MULT.RC.VE LR5 CR1 0 LR5 {{ cr.ntail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.ntail }}.L ;;
row_done:
    INC LR1 1 ; INC LR2 1 ; BEQ LR1 {{ cr.last_lane }} store_full ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR1 CR0 ;;
    INC LR4 1 ; BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
