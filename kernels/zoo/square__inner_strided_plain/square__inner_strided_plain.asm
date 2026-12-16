# The view reads in0 as [b, c] with b in in0_d1 and c in in0_d2: input row b + in0_d1 * c.
# out0 row = b * in0_d2 + c (contiguous). LR1 = out row, LR2 = input row, LR3 = b, LR4 = c, LR15 = 0.
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
bloop:
    ADD LR2 LR3 LR15 ; SET LR4 CR0 ;;
cloop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR15 ;;
    MULT.RC.VS LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.in0_d1 }} ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.in0_d2 }} cloop ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.in0_d1 }} bloop ;;
    HALT ;;
