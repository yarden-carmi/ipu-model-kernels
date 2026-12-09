    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ;;
column:
    SET LR5 CR0 ; SET LR6 LR2 ;;
group:
    SET LR7 CR0 ; SET LR8 LR6 ;;
gather:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.scalar }}.L ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.scalar }}.L ; ADD LR8 LR8 {{ cr.chunks }} ; INC LR3 1 ;;
    INC LR7 1 ; BEQ LR3 {{ cr.rows }} gathered ;;
    BLT.S LR7 {{ cr.limit }} gather ;;
gathered:
    SET LR9 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ;;
    INC LR5 1 ; SET LR6 LR8 ;;
    BLT.S LR5 {{ cr.remainder }} group ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.limit }} column_next ;;
    SET LR4 CR0 ; INC LR2 1 ;;
column_next:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.step }} column ;;
    SET LR10 CR0 ; SET LR2 LR8 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.width }} batch ;;
    HALT ;;
