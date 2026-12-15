    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.in3 }} LR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR8 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 LR8 ; LD.MULT R1 LR1 {{ cr.in2 }} ;;
    SET LR14 CR0 ; DEC LR13 1 ;;
    DEC LR14 1 ;;
element:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR13 1 ; INC LR14 2 ;;
    MULT.RC.VE LR8 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM LR14 {{ cr.one }}.L ; INC LR10 2 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR3 1 ; BLT.S LR3 LR15 element ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in3 }} LR0 ;;
    BLT.S LR10 LR8 next_row ;;
    DEC LR10 128 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
next_row:
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
