    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.identity }} CR0 identity_init ;;
    SET LR3 CR0 ; BNE LR8 CR0 full_loop ;;
    BNE LR5 CR0 single_check ;;
scaled_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; BGE.S LR2 {{ cr.valid_full }} partial_check ;;
    BEQ LR3 LR6 store_group_tail ;;
    BEQ CR0 CR0 store_full ;;
partial_check:
    BEQ LR2 {{ cr.valid_full }} store_tail ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 advance ;;
store_group_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 advance ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 advance ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
advance:
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BGE.S LR6 LR3 group_next ;;
    SET LR3 CR0 ;;
group_next:
    BLT.S LR2 LR7 next ;;
    SET LR2 CR0 ;;
next:
    BLT.S LR1 {{ cr.rows }} scaled_loop ;;
    HALT ;;
full_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.lastrow }} full_loop ;;
    HALT ;;
single_check:
    BEQ {{ cr.valid_full }} CR0 scaled_loop ;;
    DEC LR1 1 ;;
single_loop:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR4 single_loop ;;
    BGE.S LR2 {{ cr.rows }} single_done ;;
    SET LR1 LR2 ; BEQ CR0 CR0 scaled_loop ;;
single_done:
    HALT ;;
identity_init:
    SET LR3 CR0 ; BEQ LR6 CR0 identity_short ;;
identity_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; BEQ LR3 LR6 identity_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B identity_next ;;
identity_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
identity_next:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 LR7 identity_continue ;;
    SET LR3 CR0 ;;
identity_continue:
    BLT.S LR1 {{ cr.rows }} identity_loop ;;
    HALT ;;
identity_short:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.lastrow }} identity_short ;;
    HALT ;;
