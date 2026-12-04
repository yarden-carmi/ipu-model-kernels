    INC LR5 128 ; SET LR12 CR0 ;;
row:
    SET LR7 LR11 ; SET LR8 LR12 ; SET LR9 LR13 ;;
    SET LR14 CR0 ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
gather:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ;;
    DEC LR9 36 ; SUB LR7 LR7 {{ cr.step_rows }} ; ADDBI LRD2 1 ;;
    INC LR8 4 ;;
    BGE.S LR9 CR0 no_wrap ;;
    ADD LR9 LR9 {{ cr.span }} ; ADD LR7 LR7 {{ cr.span_rows }} ; DEC LR8 1 ;;
no_wrap:
    BLT.S LR8 LR5 no_carry ;;
    DEC LR8 128 ; INC LR7 1 ;;
no_carry:
    BLT.S LR6 LR5 gather ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR14 1 ;;
    SET LR6 CR0 ; INC LR10 1 ;;
    INC LR6 3 ;;
    BLT.S LR14 LR6 chunk ;;
    INC LR11 12 ; INC LR13 1 ; DEC LR15 1 ;;
    BLT.S LR13 {{ cr.span }} row_next ;;
    SET LR11 CR0 ; SET LR13 CR0 ; INC LR12 1 ;;
row_next:
    SET LR4 CR0 ; BNE LR15 CR0 row ;;
    HALT ;;
