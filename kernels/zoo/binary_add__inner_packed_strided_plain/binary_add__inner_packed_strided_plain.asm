    SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; ADDB LRD2 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDB LRD4 LR8 ; INC LR8 1 ; INC LR7 1 ;;
    BLT.S LR8 LR15 no_store ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR8 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
    BGE.S LR6 {{ cr.rows }} finish ;;
no_store:
    ADD LR1 LR1 {{ cr.step_row }} ; ADD LR13 LR13 {{ cr.step_lane }} ; BGE.S LR7 {{ cr.in0_d2 }} next_b ;;
    BLT.S LR13 LR15 element ;;
    DEC LR13 128 ; INC LR1 1 ; B element ;;
next_b:
    SET LR7 CR0 ; INC LR11 1 ;;
    BGE.S LR11 {{ cr.in0_d1 }} next_a ;;
    ADD LR10 LR10 {{ cr.in0_d0 }} ;;
    BLT.S LR10 LR15 base_ready ;;
    DEC LR10 128 ; INC LR9 1 ;;
base_ready:
    SET LR1 LR9 ; SET LR13 LR10 ; B element ;;
next_a:
    SET LR11 CR0 ; INC LR12 1 ; SET LR9 CR0 ;;
    SET LR10 LR12 ; SET LR1 LR9 ;;
    SET LR13 LR10 ; B element ;;
finish:
    HALT ;;
