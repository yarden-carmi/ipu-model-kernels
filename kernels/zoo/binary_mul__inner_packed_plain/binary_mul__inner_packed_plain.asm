    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; BNE {{ cr.identity }} CR0 fast_loop ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; B check ;;
identity:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
check:
    BNE LR3 LR10 store_full ;;
    BLT.S LR2 LR11 store_full ;;
    BEQ LR2 LR11 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B advance ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B advance ;;
store_full:
    BEQ LR2 LR9 store_full_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B advance ;;
store_full_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_pack_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
advance:
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR9 next ;;
    SET LR2 CR0 ; INC LR3 1 ; BLT.S LR3 LR10 next ;;
    SET LR3 CR0 ;;
next:
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
fast_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; BEQ LR2 LR9 fast_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ; B fast_loop ;;
fast_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ; BLT.S LR1 LR12 fast_loop ;;
    HALT ;;
