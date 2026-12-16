    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    SET LR4 CR0 ;;
    INC LR13 125 ;;
fast_batch:
    SET LR5 CR0 ;;
fast_row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; SET LR6 CR0 ; SET LR7 LR1 ;;
fast_tile:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
fast_column:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BLT.S LR8 LR13 fast_column ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.out0 }} ;;
    MULT.VE LR4 {{ cr.scale }} 0 LR4 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    BEQ LR6 {{ cr.lasttile }} fast_nextrow ;;
    INC LR3 1 ; INC LR6 1 ; B fast_tile ;;
fast_nextrow:
    INC LR3 1 ; INC LR5 1 ; INC LR0 1 ;;
    BLT.S LR5 {{ cr.s0_m }} fast_row ;;
    ADD LR1 LR1 LR15 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.s0_b }} fast_batch ;;
    HALT ;;
