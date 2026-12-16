# out[g, c, :] = in0[g, c, :] * in1[g, c, :]   g = (d0, d1) group, c = chunk of 128 lanes of d2 (K = ceil(d2 / 128) chunks).
# Rows are flat: row r = g * K + c. The last chunk of each group is a partial row: its store is ds(tail), the rest ds(128).
# Two words a row: the multiply word stores row r and loads in1 row r+1 into R0; the load word loads in0 row r+1 into R_CYCLIC.
# LR1 = in1 row to load (r+1 at the start of row r), LR3 = in0 row (r at the start of row r, the load reads it after its INC),
# LR2 = out row (the store reads it after its own INC, so it starts at -1), LR4 = group counter, LR5 = full-chunk counter.
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 1 ; DEC LR2 1 ; SET LR4 {{ cr.groups }} ;;
    SET LR5 CR0 ; SET LR6 {{ cr.fullcnt }} ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15 ;;
gloop:
    BEQ LR6 CR0 tailrow ;;
fullloop:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15 ; INC LR1 1 ; INC LR3 1 ; INC LR5 1 ; BNE LR5 {{ cr.fullm1 }} fullloop ;;
tailrow:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.tailds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15 ; INC LR1 1 ; INC LR3 1 ; SET LR5 CR0 ; BNE LR4 CR0 gloop ;;
    HALT ;;
