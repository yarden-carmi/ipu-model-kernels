    # out[c, p] = in0[c, p] * in1[c]. Rows of in0/out0: per pixel two rows (chunk 0: channels 0..127,
    # chunk 1: channels 128..; lanes past in0_d1 - 128 are padding). in1's rows sit in R0 (chunk 0) and R1 (chunk 1).
    # LR0 = 0, LR1 = in0 row, LR2 = out row, LR6 = pixel counter, LR7 = pixel count - 1, LR8 = 1.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 {{ cr.gm1 }} ; SET LR8 CR1 ;;
    DEC LR7 1 ; DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT R1 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
ploop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.all }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.all }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR7 ploop ;;
    HALT ;;
