# out0[g, k, :] = in0[g, k, :] * in1[g, k, :] for every group g (in0_d0 * in0_d1) and row k of its ceil(in0_d2/128) rows.
# The full rows of a group loop (LR10 counts them); its last row is the tail, active in cr.tail lanes only (zero pad).
# LR0 = row pointer (in0, in1, out0 share the layout), LR5 = 0 (R_CYCLIC slot), LR15 = 0 (mask shift),
# LR6 = groups - 1, LR8 = full rows - 1, LR9 = group counter, LR10 = full-row counter.
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR6 {{ cr.groupsm1 }} ; SET LR8 {{ cr.nfullm1 }} ; SET LR9 CR0 ;;
gloop:
    SET LR10 CR0 ;;
    BEQ LR10 {{ cr.nfull }} tailrow ;;
rowl:
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR10 1 ; BLT.S LR10 LR8 rowl ;;
tailrow:
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR9 1 ; BLT.S LR9 LR6 gloop ;;
    HALT ;;
