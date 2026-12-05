    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.start }}.L ;;
    SET LR3 CR0 ; SET LR4 {{ cr.start }}.H ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
pack_head:
    SET LR7 {{ cr.misc }}.H ; SET LR13 LR3 ; SET LR14 LR3 ;;
    SET LR11 LR2 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
    INC.MODP2 LR11 CR0 4 ;;
pack_row:
    SET LR9 LR1 ; SET LR15 LR11 ; SET LR8 {{ cr.kn }}.L ;;
    DEC LR15 1 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR13 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SUB LR9 LR9 {{ cr.steps }}.L ;;
pack_k:
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.steps }}.L ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR15 CR1.L ; INC LR15 1 ; DEC LR8 1 ; BNE LR8 CR1 pack_k ;;
    SET LR9 CR0 ;;
    INC LR9 127 ;;
    LD.MULT R0 LR0 {{ cr.sentinel }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 CR1.L ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR10 ; INC LR10 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 pack_last_row ;;
    ADD LR14 LR14 {{ cr.heads }}.H ; ADD LR13 LR13 {{ cr.heads }}.H ;;
    BLT.S LR14 {{ cr.misc }}.H pack_same_dim ;;
    SUB LR14 LR14 {{ cr.misc }}.H ; ADD LR1 LR1 {{ cr.reset }}.H ;;
    SET LR13 LR14 ; B pack_row ;;
pack_same_dim:
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR13 LR9 pack_row ;;
    DEC LR13 128 ; INC LR1 1 ; B pack_row ;;
pack_last_row:
    SET LR12 LR1 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
compute_head:
    SET LR7 {{ cr.kn }}.H ; SET LR10 LR4 ; SET LR11 LR2 ;;
    SET LR13 LR2 ;;
    INC.MODP2 LR13 CR0 4 ;;
    SUB LR11 LR11 LR13 ;;
compute_col:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR9 ;;
    DEC LR10 1 ; SET LR8 {{ cr.misc }}.H ; SET LR14 LR1 ;;
    DEC LR14 1 ;;
compute_tile:
    SET LR15 LR8 ; SET LR13 CR0 ;;
    BLT.S LR8 LR9 compute_tile_ready ;;
    SET LR15 LR9 ;;
compute_tile_ready:
    SUB LR8 LR8 LR15 ; DEC LR15 1 ; DEC LR13 1 ;;
    LD.MULT R0 LR14 {{ cr.packed }} ; INC LR14 1 ;;
compute_m:
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.heads }}.L ; LD.MULT R0 LR14 {{ cr.packed }} ; INC LR14 1 ; INC LR13 1 ; DEC LR15 1 ; BLT.S CR1 LR15 compute_m ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.heads }}.L ; INC LR13 1 ; BEQ LR8 CR0 compute_last_m ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B compute_tile ;;
compute_last_m:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR7 1 ; ADD LR10 LR10 {{ cr.steps }}.H ;;
    BNE LR7 CR0 compute_col ;;
    SET LR1 LR12 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.kn }}.L ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    BLT.S LR2 LR9 compute_offset_ready ;;
    DEC LR2 128 ; INC LR4 1 ;;
compute_offset_ready:
    BEQ LR3 {{ cr.heads }}.H compute_next_batch ;;
    SUB LR1 LR1 {{ cr.reset }}.L ; B pack_head ;;
compute_next_batch:
    ADD LR4 LR4 {{ cr.misc }}.L ; SET LR3 CR0 ; SET LR2 {{ cr.start }}.L ;;
    ADD LR1 LR1 {{ cr.reset }}.H ; B pack_head ;;
done:
    HALT ;;
