    SET LR0 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
    BNE LR11 CR0 row ;;
    BNE LR10 CR0 row ;;
    BNE {{ cr.ds_tail }}.L {{ cr.full }}.L row ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ;;
    BEQ {{ cr.last_row }} CR0 dense_last ;;
dense_loop:
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR9 dense_loop ;;
dense_last:
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BNE LR11 CR0 identity_row ;;
    BNE LR10 CR0 eighth_row ;;
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; B store_row ;;
identity_row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    B store_row ;;
eighth_row:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
store_row:
    BNE LR2 {{ cr.chunks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ; B next ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
    INC LR1 1 ;;
    BLE.S LR1 {{ cr.last_row }} row ;;
    HALT ;;
