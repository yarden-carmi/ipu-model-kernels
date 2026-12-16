{# out[b, n] over the lanes m: one 128-lane dot product per word. The in1 row (b, n) sits in R_CYCLIC slot 0; the in0
   rows (b, m) stream through R0, one ahead; AGG.SUM.FIRST puts the dot of row m into R_ACC lane m (post-increment
   lane counter, so it starts at -1). Branches read their counter before the word's writes: counters start one less. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR8 {{ cr.blast }}.L ;;
    DEC LR6 1 ; SET LR7 {{ cr.nlast }}.L ;;
row:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; SET LR3 LR2 ; SET LR4 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; DEC LR4 1 ; SET LR5 {{ cr.mlast }}.L ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tails }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR0 dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR9 1 ; DEC LR7 1 ; BNE LR7 CR0 row ;;
    ADD LR2 LR2 {{ cr.mm }}.L ; DEC LR8 1 ; SET LR7 {{ cr.nlast }}.L ; BNE LR8 CR0 row ;;
    HALT ;;
