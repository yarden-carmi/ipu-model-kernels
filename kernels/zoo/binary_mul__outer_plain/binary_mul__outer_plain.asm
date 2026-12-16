    # out[r, :] = in0[r, :] * in1[r, :]; one 128-lane row per iteration (rows = d0 * d2 * ceil(d1/128)).
    SET LR1 CR0 ; SET LR15 CR0 ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
