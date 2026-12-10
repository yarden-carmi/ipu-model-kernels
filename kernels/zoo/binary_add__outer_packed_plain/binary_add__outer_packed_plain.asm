    SET LR0 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; INC LR14 1 ; SET LR12 CR0 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
    INC LR9 1 ;;
i0_loop:
    SET LR7 CR0 ;;
j_loop:
    SET LR11 LR9 ;;
    ADD LR4 LR10 LR10 ;;
    BLT.S LR4 LR14 delta_flag ;;
    INC LR11 1 ;;
delta_flag:
    ADD LR4 LR7 LR10 ;;
    BLT.S LR4 LR14 delta_done ;;
    DEC LR11 1 ;;
delta_done:
    SET LR15 CR0 ; SET LR1 LR10 ; SET LR8 LR7 ;;
    SET LR4 {{ cr.width }} ;;
chunk_loop:
    SET LR5 LR14 ; SET LR6 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR4 1 ;;
    BNE LR4 LR0 k_loop ;;
    SET LR5 {{ cr.tail_valid }} ;;
k_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD2 7 ;;
    INC LR6 1 ; ADDBI LRD2 1 ;;
    BNE LR15 LR0 to_slot0 ;;
    SET LR15 LR9 ; ADD LR8 LR8 {{ cr.in0_d1 }} ;;
    BLT.S LR8 LR14 check_k ;;
    SUB LR8 LR8 LR14 ; INC LR1 1 ;;
    B check_k ;;
to_slot0:
    SET LR15 CR0 ; SET LR8 LR7 ; ADD LR1 LR1 LR11 ;;
check_k:
    BLT.S LR6 LR5 k_loop ;;
    LD.MULT R1 LR12 {{ cr.in1 }} ;;
    MULT.VE LR14 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BNE LR4 LR0 store_full ;;
    BLT.S LR5 LR14 store_tail ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    B store_done ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
store_done:
    INC LR12 1 ;;
    BNE LR4 LR0 chunk_loop ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.out0_d1 }} j_loop ;;
next_i0:
    ADD LR10 LR10 {{ cr.i0_step }} ; INC LR13 1 ;;
    BNE LR13 {{ cr.out0_d0 }} i0_loop ;;
    HALT ;;
