    // Each output row gathers one column from up to 64 input rows.
    INC LR12 128 ; INC LR10 64 ;;
column:
    SET LR6 CR0 ; SET LR7 LR5 ;;
group:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
element:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; ADD LR7 LR7 {{ cr.width_rows }} ; INC LR6 1 ;;
    INC LR11 1 ; ADDBI LRD2 1 ;;
    BGE.S LR6 {{ cr.in0_d1 }} finish_group ;;
    BLT.S LR11 LR10 element ;;
finish_group:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BGE.S LR6 {{ cr.in0_d1 }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; B group ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} group ;;
    INC LR4 1 ; INC LR8 1 ;;
    BLT.S LR4 LR12 no_wrap ;;
    SET LR4 CR0 ; INC LR5 1 ;;
no_wrap:
    BLT.S LR8 {{ cr.in0_d2 }} column ;;
    HALT ;;
