# out[c, h, :] = in0[c, h, :] * in1[h, :]   (in0 as C*H rows of 128, row c*H + h; in1 as H rows; out as in0)
# h outer: R0 = in1 row h. c inner: in0 row (c*H + h) into R_CYCLIC slot 0, then multiply by R0 and store to out row c*H + h.
# LR1 = in0 row to load, LR2 = out row, LR3 = h, LR4 = channel counter (C-1 down to 0).
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
hloop:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR4 {{ cr.lastc }} ;;
    NOP ;;
cloop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    NOP ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ADD LR1 LR1 {{ cr.hstep }} ; ADD LR2 LR2 {{ cr.hstep }} ; DEC LR4 1 ; BNE LR4 CR0 cloop ;;
    SUB LR1 LR1 {{ cr.wrapc }} ; SUB LR2 LR2 {{ cr.wrapc }} ;;
    INC LR3 1 ; BNE LR3 {{ cr.lastg }} hloop ;;
    HALT ;;
