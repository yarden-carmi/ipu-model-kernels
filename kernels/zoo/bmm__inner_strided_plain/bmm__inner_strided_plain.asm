    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }}.L ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.rowsteps }}.H ;;
    INC LR14 128 ;;
pack_head:
    SET LR4 LR1 ; SET LR5 {{ cr.cols }}.L ;;
pack_row:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR6 ;;
    INC LR6 1 ; ADD LR4 LR4 LR15 ; DEC LR5 1 ; BNE LR5 CR1 pack_row ;;
    ADD LR2 LR2 {{ cr.dotds }}.H ; DEC LR3 1 ; BEQ LR3 CR1 pack_done ;;
    BLT.S LR2 LR14 pack_head ;;
    DEC LR2 128 ; INC LR1 1 ; B pack_head ;;
pack_done:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.heads }}.L ;;
    SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
compute_head:
    SET LR7 LR1 ; SET LR8 {{ cr.rows }}.L ;;
compute_pair:
    SET LR13 CR0 ; SET LR11 CR0 ;;
    DEC LR13 1 ;;
compute_row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR10 LR6 ; SET LR12 {{ cr.cols }}.L ;;
    LD.MULT R0 LR10 {{ cr.packed }} ;;
dot_loop:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; LD.MULT R0 LR10 {{ cr.packed }} ; BLT.S CR1 LR12 dot_loop ;;
    ADD LR7 LR7 {{ cr.rowsteps }}.L ; INC LR11 1 ; BLT.S LR11 CR1 compute_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; DEC LR8 1 ; BLT.S CR1 LR8 compute_pair ;;
    ADD LR6 LR6 {{ cr.cols }}.L ; ADD LR2 LR2 {{ cr.dotds }}.H ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR14 compute_head ;;
    DEC LR2 128 ; INC LR1 1 ; B compute_head ;;
done:
    HALT ;;
