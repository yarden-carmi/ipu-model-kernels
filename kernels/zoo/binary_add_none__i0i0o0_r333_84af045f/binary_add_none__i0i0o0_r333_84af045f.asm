// Walk the underlying in0 storage in flat order. The other view makes this
// the order (d2, d1, d0) of the result.
row:
    MULT.EE LR13 CR0 0 LR13 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR11 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR1 CR0 ;;
element:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR0 CR0 ;;
    ADDB LRD0 LR7 ;;
    MULT.VE LR13 CR1 0 LR13 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 1 ; INC LR11 1 ; INC LR9 1 ;;
    ADD LR7 LR7 {{ cr.in0_d0 }} ; ADDBI LRD2 1 ; BLT.S LR9 {{ cr.eight }} no_wrap ;;
    SET LR9 CR0 ; SET LR7 LR10 ; INC LR4 1 ;;
    BLT.S LR5 {{ cr.in0_d2 }} no_wrap ;;
    SET LR5 CR0 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d1 }} no_wrap ;;
    SET LR8 CR0 ; INC LR10 1 ; SET LR4 CR0 ;;
    SET LR7 LR10 ;;
no_wrap:
    SET LR1 CR0 ; BLT.S LR11 {{ cr.width }} element ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; BLT.S LR12 {{ cr.rows }} next ;;
    HALT ;;
next:
    INC LR12 1 ; B row ;;
