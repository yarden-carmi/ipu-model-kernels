    SET LR0 {{ cr.counts }}.H ; SET LR3 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR1 CR0 ;;
head:
    SET LR2 {{ cr.sizes }}.L ; SET LR4 LR14 ; SET LR12 LR1 ;;
    ADD LR5 LR1 LR1 ;;
    ADD LR5 LR5 LR5 ;;
    ADD LR5 LR5 LR11 ;;
row:
    SET LR7 {{ cr.dimensions }}.H ; SET LR13 CR0 ;;
tile:
    SET LR8 LR4 ; ADD LR9 LR6 LR13 ; SET LR10 {{ cr.sizes }}.H ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.strides }}.L ; ADD LR9 LR9 {{ cr.strides }}.H ; DEC LR10 1 ; BLE.S LR10 CR1 store ;;
key:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.strides }}.L ; ADD LR9 LR9 {{ cr.strides }}.H ; DEC LR10 1 ; BGT.S LR10 CR1 key ;;
store:
    BGT.S LR7 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B next_row ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR13 1 ; DEC LR7 1 ; B tile ;;
next_row:
    DEC LR2 1 ; BLE.S LR2 CR1 next_head ;;
    ADD LR12 LR12 {{ cr.counts }}.L ;;
    ADD LR5 LR5 {{ cr.counts }}.L ;;
    ADD LR5 LR5 {{ cr.counts }}.L ;;
    ADD LR5 LR5 {{ cr.counts }}.L ;;
    ADD LR5 LR5 {{ cr.counts }}.L ;;
    BLT.S LR12 {{ cr.dimensions }}.L check_chunk ;;
    SUB LR12 LR12 {{ cr.dimensions }}.L ; ADD LR4 LR4 {{ cr.a_jump }} ;;
    ADD LR5 LR12 LR12 ;;
    ADD LR5 LR5 LR5 ;;
    ADD LR5 LR5 LR11 ; B row ;;
check_chunk:
    SUB LR13 LR5 LR11 ;;
    DEC LR13 128 ;;
    BLT.S LR13 CR0 row ;;
    DEC LR5 128 ; INC LR4 1 ; B row ;;
next_head:
    ADD LR6 LR6 {{ cr.b_head }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.counts }}.L head ;;
    ADD LR6 LR6 {{ cr.b_gap }} ; INC LR11 1 ; DEC LR0 1 ; BLE.S LR0 CR1 done ;;
    B batch ;;
done:
    HALT ;;
