# out0[g, c, :] = in0[g, c, :] * in1[g, c, :] for every group g (in0_d0 * in0_d1) and chunk c of ceil(in0_d2 / 128)
# 128-lane rows; the last chunk of a group keeps only (in0_d2 - 1) % 128 + 1 lanes (tail), the rest are padding.
# LR1 = in0/out0 row pointer, LR0 = in1 row pointer, LR5 = cyclic slot (0), LR15 = 0 (mask shift),
# LR7 = group counter, LR8 = full-chunk counter.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ; SET LR7 CR0 ;;
grp:
    SET LR8 CR0 ; SET LR9 {{ cr.fulls }} ;;
    BEQ LR9 CR0 tailrow ;;
fullrow:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR0 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.fullsm1 }} fullrow ;;
tailrow:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR0 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.groupsm1 }} grp ;;
    HALT ;;
