// Transpose the two lane-2 inputs directly into lane-1 output rows.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR11 127 ;;
batch:
    SET LR15 {{ cr.blocks }} ; SET LR5 LR14 ; SET LR4 LR1 ;;
block:
    SET LR12 {{ cr.d2 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR1 LR4 ;;
column:
    ADD LR10 LR5 LR7 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
gather:
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR10 {{ (in0_d2 + 127) // 128 }} ; BLT.S LR2 LR11 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR6 1 ; DEC LR12 1 ;;
    ADD LR1 LR1 {{ cr.blocks }} ;;
    BNE LR6 LR13 no_wrap ;;
    SET LR6 CR0 ; INC LR7 1 ;;
no_wrap:
    BNE LR12 CR0 column ;;
    ADD LR5 LR5 {{ cr.block_stride }} ; DEC LR15 1 ; INC LR4 1 ;;
    BNE LR15 CR0 block ;;
    SET LR1 LR4 ; ADD LR14 LR14 {{ cr.batch_stride }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.d0 }} batch ;;
    HALT ;;
