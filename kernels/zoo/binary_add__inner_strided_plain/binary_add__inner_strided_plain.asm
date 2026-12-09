    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
    SET LR12 LR13 ;;
batch:
    SET LR8 CR0 ;;
column:
    SET LR4 LR9 ; SET LR5 LR10 ; SET LR3 LR11 ;;
    SET LR6 LR12 ; SET LR7 {{ cr.dims }}.L ; SET LR2 CR0 ;;
element:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ;;
    ADD LR3 LR3 {{ cr.width }}.L ; DEC LR7 1 ; INC LR5 1 ;;
    INC LR2 1 ; BLT.S LR5 LR13 no_wrap ;;
    SET LR5 CR0 ; INC LR4 1 ;;
no_wrap:
    BEQ LR2 LR13 store_full ;;
    BNE LR7 CR0 element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B next_column ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
    INC LR1 1 ;;
    BNE LR7 CR0 element ;;
next_column:
    ADD LR9 LR9 {{ cr.step }}.L ; ADD LR10 LR10 {{ cr.step }}.H ; INC LR12 1 ;;
    BLT.S LR10 LR13 step_ok ;;
    DEC LR10 128 ; INC LR9 1 ;;
step_ok:
    ADD LR15 LR13 LR13 ;;
    BLT.S LR12 LR15 lane_ok ;;
    SET LR12 LR13 ; INC LR11 1 ;;
lane_ok:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.dims }}.H column ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.batch }}.L next_batch ;;
    HALT ;;
next_batch:
    SET LR9 LR14 ; SET LR10 CR0 ; SET LR11 CR0 ;;
batch_mul:
    ADD LR11 LR11 {{ cr.batchrows }}.L ; DEC LR9 1 ;;
    BNE LR9 CR0 batch_mul ;;
batch_ready:
    SET LR9 LR11 ; SET LR12 LR13 ; B batch ;;
