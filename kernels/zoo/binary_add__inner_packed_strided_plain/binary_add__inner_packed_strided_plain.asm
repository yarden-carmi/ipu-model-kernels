    SET LR0 CR0 ; SET LR6 CR0 ; SET LR12 CR0 ;;
batch_loop:
    SET LR4 CR0 ; SET LR5 LR12 ; SET LR7 {{ cr.width }} ;;
    SET LR1 LR4 ; SET LR2 LR5 ; SET LR3 {{ cr.columns }} ;;
row_loop:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR14 {{ cr.lanes }} ;;
element_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD8 7 ; ADD LR1 LR1 {{ cr.step_row }} ;;
    ADDBI LRD8 1 ; ADD LR2 LR2 {{ cr.step_lane }} ; DEC LR3 1 ;;
    BLT.S LR2 {{ cr.lanes }} no_carry ;;
    DEC LR2 128 ; INC LR1 1 ;;
no_carry:
    BNE LR3 CR0 no_wrap ;;
    ADD LR5 LR5 {{ cr.batch }} ; SET LR3 {{ cr.columns }} ;;
    BLT.S LR5 {{ cr.lanes }} base_ready ;;
    DEC LR5 128 ; INC LR4 1 ;;
base_ready:
    SET LR1 LR4 ; SET LR2 LR5 ;;
no_wrap:
    DEC LR14 1 ; BNE LR14 CR1 element_loop ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 row_loop ;;
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.batch }} batch_loop ;;
    HALT ;;
