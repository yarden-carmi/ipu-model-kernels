// Gather a column into a packed output row, then add its folded constant.
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 CR0 ;;
column:
    SET LR10 LR9 ; SET LR6 CR0 ;;
group:
    SET LR5 LR10 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ;;
element:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD2 0 ; ADD LR5 LR5 LR13 ; INC LR6 1 ; INC LR7 1 ;;
    ADDBI LRD2 1 ; BLT.S LR6 LR11 more_elements ;;
    B finish_group ;;
more_elements:
    BLT.S LR7 {{ cr.sixtyfour }} element ;;
finish_group:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BEQ LR6 LR11 last_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR10 LR5 ;;
    INC LR1 1 ; B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR8 1 ; INC LR4 1 ; BLT.S LR8 LR12 next_column ;;
    HALT ;;
next_column:
    BLT.S LR4 {{ cr.onetwentyeight }} column ;;
    SET LR4 CR0 ; INC LR9 1 ; B column ;;
