# out[row, lanes] = in0[row, lanes] * in1[row, lanes]; a row is one (d0, d2) pair, its 128 lanes are d1.
# Each row needs two loads (in0 into the cyclic buffer, in1 into R0), one load a word, so two words a row.
# Word A: the product of row j (R0 = in1 row j, cyclic slot 0 = in0 row j), its store, and the in0 load of row j+1.
# Word B: the in1 load of row j+1 into R0 and the loop count. Loads read their pointer after the word's own writes.
# LR0 = 0 (slot and zero), LR1 = in0 row pointer, LR2 = in1 row pointer, LR3 = out row, LR4 = loop count.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.cnt }} ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR0 loop ;;
    HALT ;;
