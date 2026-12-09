// Gather each column into the packed output row.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
column:
    SET LR14 CR0 ; SET LR15 LR12 ;;
group:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.group_last }} ; BLT.S LR14 LR8 gather ;;
    SET LR6 LR7 ;;
gather:
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
gather_loop:
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; ADD LR15 LR15 {{ cr.width_rows }} ; INC LR5 1 ;;
    ADDBI LRD2 1 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BLT.S LR5 LR6 gather_loop ;;
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BLT.S LR14 LR8 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; B next_group ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
next_group:
    INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR8 group ;;
    INC LR10 1 ; INC LR11 1 ; BLT.S LR10 {{ cr.lanes }} next_column ;;
    SET LR10 CR0 ; INC LR12 1 ;;
next_column:
    BLT.S LR11 {{ cr.columns }} column ;;
    HALT ;;
