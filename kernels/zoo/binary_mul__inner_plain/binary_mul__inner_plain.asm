# out0[a, c, b, :] = in0[a, b, c, :] * in1 ; out row (a*nc + c)*nb + b (rows [0, 2, 1])
# row:  in1 row c (in1 [1,1,nc,128]) multiplies every in0 row (a, b, c); col: in1 row b, lane 0 scalar.
# LR6 = a-base of in0 rows, LR2 = c-base (a*nb*nc + c), LR4 = in0 row address (+nc per b), LR1 = out row (sequential),
# LR9 = c counter, LR8 = b counter, LR7 = a counter, LR5 = cyclic slot 0, LR15 = 0 (mask shift), LR10 = scalar lane 0.
    SET LR6 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
agrp:
    SET LR2 LR6 ; SET LR9 CR0 ;;
cgrp:
{% if broadcast == 'row' %}
    LD.MULT R0 LR9 {{ cr.in1 }} ; SET LR4 LR2 ; SET LR8 CR0 ;;
{% else %}
    SET LR4 LR2 ; SET LR8 CR0 ;;
{% endif %}
bgrp:
{% if broadcast != 'row' %}
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
{% if broadcast == 'row' %}
    MULT.RC.VV LR5 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.nc }} ;;
{% else %}
    MULT.RC.VE LR5 LR10 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.nc }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.nb }} bgrp ;;
    INC LR9 1 ; INC LR2 1 ;;
    BLT.S LR9 {{ cr.nc }} cgrp ;;
    ADD LR6 LR6 {{ cr.nbnc }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.na }} agrp ;;
    HALT ;;
