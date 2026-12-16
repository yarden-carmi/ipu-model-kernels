# out0[b, :] = in0[b*inner : b*inner + inner] * in1[:] (row broadcast). inner = 64, so output row b reads in0 row b // 2
# at lane shift (b % 2) * inner (MULT.RC rotates the loaded row). LR0 = in0 row, LR1 = out row, LR2 = shift (0 / inner),
# LR3 = parity (0 / 1; adds 1 to the in0 row after each odd b), LR7 = b counter, LR5 = cyclic slot 0, LR15 = 0.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ; SET LR12 {{ cr.inner }} ;;
    SET LR13 {{ cr.one }} ;;
bgrp:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR2 R0 0 LR15 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR7 1 ;;
    ADD LR0 LR0 LR3 ; SUB LR3 LR13 LR3 ; SUB LR2 LR12 LR2 ;;
    BLT.S LR7 {{ cr.nb }} bgrp ;;
    HALT ;;
