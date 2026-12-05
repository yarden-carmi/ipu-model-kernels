    SET LR5 CR0 ; SET LR10 CR0 ; INC LR7 128 ;;
batch:
    SET LR4 CR0 ; SET LR6 LR10 ; SET LR12 {{ cr.first_boundary }} ;;
    SET LR9 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    ADDB LRD0 LR10 ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.VE LR11 CR1 0 LR11 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR8 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; ADDB LRD0 {{ cr.in0_d0 }} ; ADDBI LRD2 1 ; ADD LR6 LR6 {{ cr.in0_d0 }} ;;
    BLT.S LR6 LR12 check_lane ;;
    INC LR4 1 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    ADDB LRD0 LR10 ; BEQ LR12 {{ cr.in0_d2 }} reset_dimension ;;
    SET LR12 {{ cr.in0_d2 }} ; B boundary_done ;;
reset_dimension:
    SET LR6 LR10 ; SET LR12 {{ cr.first_boundary }} ;;
boundary_done:
    BGE.S LR8 LR7 row_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; B gather ;;
check_lane:
    BLT.S LR8 LR7 gather ;;
row_done:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR11 CR1 0 LR11 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR13 LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.rows_per_batch }} row ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.in0_d0 }} batch ;;
    HALT ;;
