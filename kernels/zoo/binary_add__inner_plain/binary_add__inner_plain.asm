    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
column:
    ADD LR9 LR3 LR7 ; SET LR10 {{ cr.sizes }}.L ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
group:
    SET LR11 CR0 ;;
gather:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; SET LR4 LR11 ; INC LR11 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.scalar }}.L ; ADD LR9 LR9 {{ cr.steps }}.L ; DEC LR10 1 ;;
    BEQ LR10 CR0 last_group ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR11 {{ cr.scalar }}.H gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR6 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.scalar }}.H lane_ok ;;
    SET LR8 CR0 ; INC LR7 1 ;;
lane_ok:
    BLT.S LR6 {{ cr.sizes }}.H column ;;
    ADD LR3 LR3 {{ cr.batch_step }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batch }}.L batch ;;
    HALT ;;
