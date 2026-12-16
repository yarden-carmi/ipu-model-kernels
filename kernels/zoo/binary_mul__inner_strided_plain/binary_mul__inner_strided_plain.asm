# out0[a, b, c, :] = in0[a, b, c, :] * in1[a, c, b] : in1 row a*nc+c holds the nb channel scalars in lanes 0..nb-1
# LR1 = in0/out0 row pointer (sequential), LR0 = in1 row pointer, LR2 = in1 row base of group a,
# LR10 = channel b (scalar lane), LR5 = cyclic slot (0), LR15 = 0 (mask shift), LR7 = a counter, LR8 = b counter, LR9 = c counter.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
agrp:
    SET LR10 CR0 ; SET LR8 CR0 ;;
bgrp:
    SET LR9 CR0 ; SET LR0 LR2 ; SET LR4 LR8 ;;
crow:
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
    MULT.RC.VE LR5 LR10 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 6 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR0 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.nc }} crow ;;
    INC LR10 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.nb }} bgrp ;;
    ADD LR2 LR2 {{ cr.nc1 }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.na }} agrp ;;
    HALT ;;
