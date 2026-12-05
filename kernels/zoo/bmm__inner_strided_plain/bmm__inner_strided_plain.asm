    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.start }}.L ;;
    SET LR3 {{ cr.counts }}.L ; SET LR4 CR0 ;;
    SET LR13 LR15 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ; INC LR11 3 ;;
pack_head:
    SET LR5 CR0 ; SET LR6 LR2 ;;
pack_block:
    BLT.S LR6 LR9 pack_block_done ;;
    DEC LR6 128 ; INC LR5 1 ; B pack_block ;;
pack_block_done:
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 16 ;;
pack_align:
    BLT.S LR6 LR12 pack_aligned ;;
    DEC LR6 16 ; INC LR10 16 ; B pack_align ;;
pack_aligned:
    ADD LR8 LR1 LR5 ; SET LR7 {{ cr.sizes }}.L ;;
pack_row:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR9 ;;
    DEC LR8 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ; SET LR14 LR6 ;;
pack_shift:
    BLT.S LR11 LR14 pack_shift_three ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR4 ;;
    INC LR4 1 ; ADD LR8 LR8 {{ cr.strides }}.L ; DEC LR7 1 ;;
    BNE LR7 CR0 pack_row ;;
    ADD LR2 LR2 {{ cr.counts }}.H ; DEC LR13 1 ; DEC LR3 1 ;;
    BEQ LR3 CR0 compute_start ;;
    BNE LR13 CR0 pack_head ;;
    SET LR13 LR15 ; SET LR2 {{ cr.start }}.L ; ADD LR1 LR1 {{ cr.strides }}.H ; B pack_head ;;
pack_shift_three:
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ; DEC LR14 3 ; B pack_shift ;;
compute_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.counts }}.L ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
compute_head:
    ADD LR7 LR6 LR5 ; SET LR8 {{ cr.sizes }}.H ;;
compute_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR2 ; SET LR10 {{ cr.sizes }}.L ;;
compute_tile:
    SET LR14 LR10 ; SET LR11 CR0 ;;
    BLT.S LR10 LR13 tile_ready ;;
    SET LR14 LR13 ;;
tile_ready:
    SET LR12 LR14 ; DEC LR11 1 ;;
    DEC LR12 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.packed }} LR0 ; BEQ LR12 CR0 last_dot ;;
compute_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR9 {{ cr.packed }} LR0 ; INC LR9 1 ; INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR1 compute_dot ;;
last_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.ds }}.L ; INC LR11 1 ; INC LR9 1 ; SUB LR10 LR10 LR14 ;;
    BEQ LR10 CR0 output_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B compute_tile ;;
output_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 LR15 ; DEC LR8 1 ;;
    INC LR4 1 ; BNE LR8 CR0 compute_row ;;
    ADD LR2 LR2 {{ cr.sizes }}.L ; INC LR5 1 ; DEC LR3 1 ;;
    BEQ LR3 CR0 done ;;
    BLT.S LR5 LR15 compute_head ;;
    SET LR5 CR0 ; ADD LR6 LR6 {{ cr.start }}.H ; B compute_head ;;
done:
    HALT ;;
