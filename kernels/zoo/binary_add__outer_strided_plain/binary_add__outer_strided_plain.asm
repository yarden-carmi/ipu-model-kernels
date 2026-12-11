    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ; DEC LR5 1 ;;
batch:
    SET LR11 LR10 ; SET LR9 CR0 ;;
pixel:
    SET LR1 LR11 ; SET LR6 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR6 LR15 last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR6 1 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ;;
    ADD LR11 LR11 {{ cr.pixel_group }} ; INC LR9 1 ; BLT.S LR9 {{ cr.pixels }} pixel ;;
    ADD LR10 LR10 {{ cr.src_stride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
