# out0[a, b, c, :] = in0[a, b, c, :] * in1[0, 0, c, :]   (in1 repeats along d1 = b)
# Row of in0/out0 (a, b, c) = (a*nb + b)*nc + c. in1 row c is loaded once per (a, c) into R0 and reused for every b.
# LR0 = in1 row pointer, LR2 = row base of group a, LR3 = row of (a, b=0, c), LR4 = in0 row pointer,
# LR1 = out0 row pointer, LR5 = cyclic slot (0), LR15 = mask shift (0), LR7 = a counter, LR8 = c counter, LR9 = b counter.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
agrp:
    SET LR3 LR2 ; SET LR8 CR0 ; SET LR0 CR0 ;;
cgrp:
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR4 LR3 ; SET LR1 LR3 ; SET LR9 CR0 ;;
bgrp:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADD LR4 LR4 {{ cr.nc }} ; ADD LR1 LR1 {{ cr.nc }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.nb }} bgrp ;;
    INC LR0 1 ; INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.nc }} cgrp ;;
    ADD LR2 LR2 {{ cr.nc1 }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.na }} agrp ;;
    HALT ;;
