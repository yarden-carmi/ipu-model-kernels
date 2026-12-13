    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR3 ; INC LR0 1 ;;
row:
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
lane:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.RC.VE LR3 LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR0 2 ;;
    INC LR6 1 ; ADDBI LRD8 1 ; ADDBI LRD10 1 ; BLT.S LR6 {{ cr.lastlane }} lane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR13 row ;;
    HALT ;;
