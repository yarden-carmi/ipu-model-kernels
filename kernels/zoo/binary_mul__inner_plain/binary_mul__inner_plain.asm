# out0[c, r, :] = in0[c, r, :] * in1[r, :] for every channel c (in0_d1) and row r (in0_d2); rows are 128 lanes.
# LR0 = row r (in1 row, also the loop row), LR1 = in0/out0 row pointer (c*rowstep + r), LR4 = channel counter.
# LR5 = 0 (R_CYCLIC slot), LR15 = 0 (mask shift), LR6 = nrows, LR7 = ncols, LR8 = rowstep.
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR6 {{ cr.nrows }} ; SET LR7 {{ cr.ncols }} ; SET LR8 {{ cr.rowstep }} ;;
rloop:
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    ADD LR1 LR0 LR15 ; SET LR4 CR0 ;;
cloop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR4 1 ;;
    ADD LR1 LR1 LR8 ; BLT.S LR4 LR7 cloop ;;
    INC LR0 1 ;;
    BLT.S LR0 LR6 rloop ;;
    HALT ;;
