// Gather the packed transposed input directly into each output row.
    SET LR1 CR0 ; SET LR10 CR0 ; INC LR13 128 ;;
batch:
    SET LR9 {{ cr.d1 }} ; SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR11 64 ;;
    SET LR12 LR10 ;;
row:
    SET LR2 LR12 ; SET LR3 LR14 ;;
normalize:
    BLT.S LR2 LR13 normalized ;;
    DEC LR2 128 ; INC LR3 1 ; B normalize ;;
normalized:
    SET LR4 LR3 ; SET LR7 {{ cr.d2 }} ;;
chunk:
    SET LR5 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.scalar }}.L ; ADD LR4 LR4 {{ cr.step_row }} ; DEC LR7 1 ;;
    INC LR5 1 ; BEQ LR7 CR0 last_chunk ;;
    BLT.S LR5 LR13 gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR8 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B chunk ;;
last_chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR8 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; DEC LR9 1 ; DEC LR11 1 ;;
    BEQ LR9 CR0 next_batch ;;
    ADD LR12 LR12 {{ cr.d0 }} ; BNE LR11 CR0 row ;;
    INC LR11 64 ; SET LR12 LR10 ; ADD LR14 LR14 {{ cr.group_rows }} ; B row ;;
next_batch:
    INC LR10 1 ; BLT.S LR10 {{ cr.d0 }} batch ;;
    HALT ;;
