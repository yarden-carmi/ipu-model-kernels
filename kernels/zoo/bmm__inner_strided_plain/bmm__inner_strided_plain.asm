    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;; INC LR3 64 ;;
    BNE {{ cr.k128 }}.L LR3 original_start ;;
    BEQ {{ cr.bn }}.L {{ cr.phead }}.H transpose_start ;;
original_start:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
    SET LR6 CR0 ; SET LR15 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR9 CR0 ;;
tile:
    ADD LR10 LR3 LR9 ; SET LR14 LR7 ; SET LR6 LR2 ;;
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; SET LR11 {{ cr.k128 }}.L ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR11 1 ; ADD LR10 LR10 {{ cr.tiles }} ;;
    BEQ LR11 CR0 write_tile ;;
    ADD LR14 LR2 {{ cr.k128 }}.L ;;
    BLE.S LR14 {{ cr.k128 }}.H fast_prep ;;
inner:
    INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 have_a ;;
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
have_a:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; ADD LR10 LR10 {{ cr.tiles }} ; BGT.S LR11 CR1 inner ;;
    B write_tile ;;
fast_prep:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; SET LR14 CR1 ;;
    INC LR14 1 ; BEQ LR11 CR1 fast_last ;;
fast_inner:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR6 1 ; ADD LR10 LR10 {{ cr.tiles }} ; DEC LR11 1 ; BGT.S LR11 LR14 fast_inner ;;
fast_last:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR10 LR10 {{ cr.tiles }} ;;
write_tile:
    ADD LR14 LR9 CR1 ;;
    BLT.S LR14 {{ cr.tiles }} write_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR4 ; INC LR4 1 ; INC LR9 1 ;;
    B tile_written ;;
write_full:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR4 ; INC LR4 1 ; INC LR9 1 ;;
tile_written:
    BLT.S LR9 {{ cr.tiles }} tile ;;
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.bn }}.L pack_start ;;
    SUB LR3 LR10 LR9 ; ADD LR2 LR2 {{ cr.k128 }}.L ;;
    INC LR3 1 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
normalize:
    BLT.S LR2 LR6 normalized ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize ;;
normalized:
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.phead }}.H head ;;
    SET LR15 CR0 ; SET LR2 CR0 ; ADD LR1 LR1 LR13 ;;
    ADD LR3 LR3 LR12 ; B head ;;
pack_start:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; DEC LR2 1 ;;
pack_column:
    SET LR6 CR0 ; SET LR8 LR4 ;;
pack_head:
    SET LR1 LR8 ; SET LR7 CR0 ; SET LR9 {{ cr.m }} ;;
    DEC LR7 1 ;;
pack_element:
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ; ADD LR1 LR1 {{ cr.tiles }} ; DEC LR9 1 ;;
    SET LR14 {{ cr.k128 }}.H ;;
    DEC LR14 1 ;;
    BEQ LR7 LR14 pack_full ;;
    BGT.S LR9 CR0 pack_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B pack_next ;;
pack_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    BGT.S LR9 CR0 pack_element ;;
pack_next:
    ADD LR8 LR8 {{ cr.phead }}.L ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.bn }}.L pack_head ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR3 {{ cr.bn }}.H pack_more ;;
    HALT ;;
pack_more:
    BLT.S LR5 {{ cr.k128 }}.H pack_column ;;
    SET LR5 CR0 ; INC LR4 1 ; B pack_column ;;
transpose_start:
    SET LR15 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    SET LR12 CR0 ;; DEC LR12 1 ;;
transpose_col:
    SET LR11 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    SET LR8 CR0 ;;
transpose_head:
    ADD LR5 LR10 LR14 ; SET LR6 CR0 ; SET LR7 LR8 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
transpose_feature:
    MULT.EE LR13 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.tiles }} ; INC LR6 1 ;;
    BEQ LR6 {{ cr.k128 }}.L transpose_ready ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR7 1 ; B transpose_feature ;;
transpose_ready:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR4 LR9 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR6 {{ cr.k128 }}.H ;;
    DEC LR6 1 ;;
transpose_row:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dsfull }}.L ; INC LR2 1 ; ADD LR4 LR4 {{ cr.arows }} ; INC LR3 1 ;;
    BEQ LR2 LR6 transpose_full ;;
    BLT.S LR3 {{ cr.m }} transpose_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; B transpose_next ;;
transpose_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ; BLT.S LR3 {{ cr.m }} transpose_row ;;
transpose_next:
    SUB LR10 LR5 LR14 ; INC LR11 1 ; INC LR8 64 ;;
    BLT.S LR8 {{ cr.k128 }}.H transpose_head_check ;;
    SET LR8 CR0 ; INC LR9 1 ;;
transpose_head_check:
    BLT.S LR11 {{ cr.bn }}.L transpose_head ;;
    INC LR15 1 ; INC LR13 1 ;;
    BEQ LR15 {{ cr.bn }}.H transpose_done ;;
    BLT.S LR13 {{ cr.k128 }}.H transpose_col ;;
    SET LR13 CR0 ; INC LR14 1 ; B transpose_col ;;
transpose_done:
    HALT ;;
copy_head:
    SET LR4 {{ cr.m }} ;;
copy_row:
    SET LR5 {{ cr.tiles }} ;;
copy_tile:
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; DEC LR5 1 ; BGT.S LR5 CR1 copy_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR4 1 ; BGT.S LR4 CR1 copy_row ;;
    DEC LR3 1 ; BGT.S LR3 CR1 copy_head ;;
    HALT ;;
copy_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B copy_tile ;;
    HALT ;;
