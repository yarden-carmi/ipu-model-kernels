    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; DEC LR11 1 ; SET LR12 {{ cr.m }} ;;
row:
    SET LR2 CR0 ; SET LR6 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR3 LR2 ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR8 {{ cr.n }} ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    DEC LR8 2 ; BEQ LR6 CR1 last_chunk ;;
    BEQ LR2 CR0 first_chunk ;;
more:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 LR8 more ;;
    B chunk_end ;;
first_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 LR8 first_chunk ;;
    B chunk_end ;;
last_chunk:
    BEQ LR2 CR0 last_first ;;
last_more:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.tailds }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 LR8 last_more ;;
    B chunk_end ;;
last_first:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.tailds }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 LR8 last_first ;;
chunk_end:
    INC LR2 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR1 row ;;
    HALT ;;
