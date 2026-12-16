    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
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
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR3 {{ cr.bn }}.L ; SET LR4 CR0 ;;
    INC LR4 128 ;;
pack_head:
    SET LR4 {{ cr.m }} ; SET LR7 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
    DEC LR7 1 ; INC LR5 126 ; INC LR9 127 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
pack_row:
    SET LR8 {{ cr.bn }}.H ;;
pack_tile:
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    DEC LR6 1 ; INC LR1 1 ;;
pack_element:
    MULT.EE LR6 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; BEQ LR7 LR5 pack_full ;;
pack_continue:
    BEQ LR8 CR0 pack_row_done ;;
    BLT.S LR6 LR9 pack_element ;;
    B pack_tile ;;
pack_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B pack_continue ;;
pack_row_done:
    DEC LR4 1 ; BGT.S LR4 CR1 pack_row ;;
pack_store_last:
    BLT.S LR7 CR0 pack_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
pack_next:
    DEC LR3 1 ; BGT.S LR3 CR1 pack_head ;;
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
