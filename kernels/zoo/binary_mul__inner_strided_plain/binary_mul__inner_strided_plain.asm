    # out[r, :] = in0[r, :] * scalar (a row of 128 equal lanes); one 128-lane row per word.
    # Fast path (d2 a multiple of 128, every chunk full): one word per row. LD and store addresses
    # are read after the word's INC; branches read the counter before its INC.
    # Ragged path (d2 not a multiple of 128): the chunked loop below, its last chunk cut to the tail.
    BNE {{ cr.ragged }} CR0 ragged ;;
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; DEC LR4 1 ;;
    LD.MULT R0 LR15 {{ cr.reinject }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ; INC LR1 1 ;;
frowloop:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.rowsm2 }} frowloop ;;
    HALT ;;
ragged:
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
