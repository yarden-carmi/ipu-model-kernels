    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.src }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
outer:
    SET LR4 CR0 ; SET LR5 {{ cr.dst }} ; SET LR6 LR8 ;;
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
gather:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 6 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR7 1 ;;
    ADDBI LRD4 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR7 {{ cr.count }} gather ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADDBI LRD2 2 ; INC LR1 1 ;;
    INC LR9 1 ; BLT.S LR1 {{ cr.count }} outer ;;
    SET LR1 CR0 ; SET LR3 {{ cr.src }} ; INC LR8 1 ;;
    INC LR10 1 ; BLT.S LR10 {{ cr.stride }} next ;;
    SET LR10 CR0 ; ADD LR8 LR8 {{ cr.gap }} ;;
next:
    BLT.S LR9 {{ cr.rows }} outer ;;
    HALT ;;
