    SET LR0 CR0 ; SET LR1 {{ cr.start }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
row:
    SET LR4 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR4 {{ cr.chunk_last }} last_chunk ;;
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; B chunk ;;
last_chunk:
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR3 1 ; BLT.S LR3 {{ cr.row_last }} row ;;
    HALT ;;
