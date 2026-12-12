{# Broadcast the selected M lane from each feature row into an N vector. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 {{ cr.in0_d0 }} ; SET LR10 {{ cr.in0_d1 }} ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
    INC LR12 127 ;;
    INC LR12 1 ;;
batch_row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR6 {{ cr.k }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
    DEC LR6 1 ; BEQ LR6 CR0 feature_done ;;
feature:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.pitch }} ; BNE LR6 CR0 feature ;;
feature_done:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR10 1 ; BEQ LR10 CR1 batch_done ;;
    INC LR11 1 ;;
    BLT.S LR11 LR12 batch_row ;;
    SET LR11 CR0 ; INC LR8 1 ; B batch_row ;;
batch_done:
    DEC LR9 1 ; BEQ LR9 CR1 done ;;
    ADD LR8 LR8 {{ cr.batchstep }} ; SET LR11 CR0 ; SET LR10 {{ cr.in0_d1 }} ; B batch_row ;;
done:
    HALT ;;
