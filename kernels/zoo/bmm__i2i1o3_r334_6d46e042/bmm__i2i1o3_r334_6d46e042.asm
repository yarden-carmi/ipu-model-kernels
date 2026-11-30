    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR4 {{ cr.heads }}.L ;;
head:
    SET LR5 {{ cr.rows_batches }}.L ; SET LR6 LR0 ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 LR1 ; SET LR8 {{ cr.ds }}.H ;;
tile:
    SET LR9 LR7 ; SET LR10 LR3 ; SET LR11 {{ cr.reduction }}.L ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; DEC LR10 1 ; DEC LR11 2 ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; ADD LR9 LR9 LR13 ; INC LR10 1 ; BEQ LR11 CR0 reduce_last ;;
reduce:
    MULT.RC.VE LR15 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; ADD LR9 LR9 LR13 ; INC LR10 1 ; DEC LR11 1 ; BGT.S LR11 CR1 reduce ;;
reduce_last:
    MULT.RC.VE LR15 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR8 1 ; INC LR10 1 ;;
    BEQ LR8 CR0 last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ;;
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ; INC LR7 1 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ;;
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ; ADD LR6 LR6 {{ cr.stride }}.L ; DEC LR5 1 ;;
    INC LR2 1 ;;
    BGT.S LR5 CR0 row ;;
    ADD LR1 LR1 {{ cr.stride }}.H ; DEC LR4 1 ; BEQ LR4 CR1 batch_end ;;
    BNE LR3 {{ cr.full }}.H next_offset ;;
    SET LR3 CR0 ; INC LR0 1 ; B head ;;
next_offset:
    ADD LR3 LR3 {{ cr.reduction }}.L ; B head ;;
batch_end:
    DEC LR12 1 ; SET LR4 {{ cr.heads }}.L ; BEQ LR12 CR1 pack_init ;;
    ADD LR0 LR0 {{ cr.agap }} ; ADD LR1 LR1 {{ cr.bgap }} ; SET LR3 CR0 ; B head ;;
pack_init:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR13 {{ cr.rows_batches }}.L ;;
pack_sizes:
    ADD LR8 LR8 {{ cr.ds }}.H ; ADD LR14 LR14 {{ cr.reduction }}.H ; DEC LR13 1 ; BGT.S LR13 CR1 pack_sizes ;;
    ADD LR8 LR8 LR8 ;;
    SET LR13 {{ cr.heads }}.L ;;
pack_stride:
    ADD LR9 LR9 LR8 ; DEC LR13 1 ; BGT.S LR13 CR1 pack_stride ;;
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 {{ cr.heads }}.L ;;
    SET LR15 CR0 ; SET LR13 CR0 ; DEC LR6 1 ;;
    INC LR13 128 ;;
pack_head:
    SET LR11 {{ cr.rows_batches }}.H ; SET LR12 LR0 ;;
pack_batch:
    SET LR7 LR12 ; SET LR2 CR0 ; SET LR3 {{ cr.reduction }}.H ;;
    SET LR4 LR14 ; SET LR5 CR0 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ; SET LR1 LR7 ;;
    INC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    SET LR1 LR13 ;;
    DEC LR1 1 ;;
pack_element:
    MULT.EE LR2 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.heads }}.H ; INC LR1 1 ;;
    MULT.EE LR1 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR5 {{ cr.heads }}.H ; DEC LR3 1 ;;
    INC LR2 1 ; INC LR5 1 ; DEC LR4 1 ; BEQ LR4 CR1 pack_finish ;;
    BEQ LR3 CR0 pack_next_row ;;
    BNE LR2 LR13 pack_check_output ;;
    SET LR2 CR0 ; INC LR7 2 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ; SET LR1 LR7 ;;
    INC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    SET LR1 LR13 ;;
    DEC LR1 1 ; B pack_check_output ;;
pack_next_row:
    SET LR3 {{ cr.reduction }}.H ; SET LR2 CR0 ; INC LR7 2 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ; SET LR1 LR7 ;;
    INC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    SET LR1 LR13 ;;
    DEC LR1 1 ;;
pack_check_output:
    BNE LR5 LR13 pack_element ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR5 CR0 ; B pack_element ;;
pack_finish:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; ADD LR12 LR12 LR9 ; DEC LR11 1 ; BGT.S LR11 CR1 pack_batch ;;
    ADD LR0 LR0 LR8 ; DEC LR10 1 ; BGT.S LR10 CR1 pack_head ;;
    HALT ;;
