# out0[g, k, :] = in0[g, k, :] * in1[k, :] for every group g (in0_d0 * in0_d1) and row k of in0_d2 rows of 128.
# Rows are stored g-major: row of (g, k) = g * in0_d2 + k. in1 is one row per k, shared by all groups.
# LR0 = k (in1 row, loaded into R_CYCLIC slot LR5 = 0), LR1 = in0/out0 row pointer of (g, k), LR15 = 0 (mask shift),
# LR6 = groups - 1, LR8 = rows - 1, LR7 = group counter.
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
kloop:
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ; SET LR1 LR0 ; SET LR7 CR0 ;;
    SET LR6 {{ cr.groupsm1 }} ; SET LR8 {{ cr.rowsm1 }} ; SET LR15 CR0 ;;
gloop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADD LR1 LR1 {{ cr.in0_d2 }} ; INC LR7 1 ; BLT.S LR7 LR6 gloop ;;
    INC LR0 1 ; BLT.S LR0 LR8 kloop ;;
    HALT ;;
