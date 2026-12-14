    // Both inputs use the output's packed layout, so a row-wise product
    // avoids a spatial row permutation and packing in the kernel. Two loads
    // per product require two words on the single-load instruction path.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; BLT.S LR1 LR12 loop ;;
    HALT ;;
