    # out[r, :] = in0[r, :] * reinject (a row of 128 equal lanes); one 128-lane row per trip.
    # rows = d0 * d1 * ceil(d2 / 128); a row group is the chunks of one (d0, d1) line: its last chunk is cut to the tail.
    SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
    LD.MULT R0 LR15 {{ cr.reinject }} ;;
rowloop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ; BEQ LR5 {{ cr.chunksm1 }} lastch ;;
fullch:
    NOP ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; B rowloop ;;
lastch:
    NOP ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; SET LR5 CR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BLT.S LR1 {{ cr.rowsm1 }} rowloop ;;
    HALT ;;
