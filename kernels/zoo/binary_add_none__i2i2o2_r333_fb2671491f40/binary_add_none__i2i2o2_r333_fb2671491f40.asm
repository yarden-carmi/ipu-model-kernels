    INC LR15 128 ; INC LR13 {{ out0_d2 // 128 }} ;;
row:
    SET LR4 LR7 ; SET LR5 LR8 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ out0_d1 // 128 }} ;;
    ADDBI LRD2 1 ; INC LR12 1 ; INC LR5 {{ out0_d1 % 128 }} ;;
    BLT.S LR5 LR15 no_carry ;;
    DEC LR5 128 ; INC LR4 1 ;;
no_carry:
    BLT.S LR12 LR15 gather ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.blocks }} finish ;;
    ADD LR7 LR7 {{ cr.out0_d1 }} ; INC LR9 1 ;;
    BLT.S LR9 LR13 row ;;
    SET LR9 CR0 ; SET LR7 LR10 ; INC LR8 1 ;;
    BLT.S LR8 LR15 row ;;
    SET LR8 CR0 ; INC LR10 1 ;;
    SET LR7 LR10 ; B row ;;
finish:
    HALT ;;
