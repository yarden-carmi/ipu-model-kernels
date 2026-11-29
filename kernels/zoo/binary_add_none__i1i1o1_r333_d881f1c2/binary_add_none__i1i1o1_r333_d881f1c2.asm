outer:
    SET LR5 LR12 ; SET LR6 LR11 ; SET LR7 CR0 ;;
    SET LR4 CR0 ; SET LR10 CR0 ;;
pixel:
    SET LR3 CR0 ; SET LR9 CR0 ;;
gather:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR9 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADD LR3 LR3 {{ cr.byte_step }} ; ADD LR5 LR5 {{ cr.row_step }} ; INC LR6 4 ;;
    BLT.S LR6 {{ cr.out0_d2 }} no_carry ;;
    SUB LR5 LR5 {{ cr.plane }} ; SUB LR6 LR6 {{ cr.out0_d2 }} ; INC LR7 1 ;;
    INC LR4 1 ;;
    BLT.S LR7 {{ cr.out0_d1 }} lane_check ;;
    SET LR7 CR0 ; SET LR4 CR0 ; ADD LR5 LR5 LR13 ; BEQ LR0 CR0 no_carry ;;
lane_check:
    BLT.S LR4 LR15 no_carry ;;
    SET LR4 CR0 ; INC LR5 1 ;;
no_carry:
    BLT.S LR9 LR15 check_end ;;
    BEQ LR0 CR0 store_full ;;
check_end:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d1 }} gather ;;
    BEQ LR0 CR0 store_tail ;;
store_full:
    INC LR2 1 ;;
    BGE.S LR2 {{ cr.out0_d1 }} store_tail ;;
    LD.MULT R1 LR8 {{ cr.in1 }} ;;
    MULT.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; BEQ LR0 CR0 pixel ;;
store_tail:
    LD.MULT R1 LR8 {{ cr.in1 }} ;;
    MULT.VE LR15 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR2 CR0 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d2 }} pixel ;;
    ADD LR12 LR12 {{ cr.blocks }} ; INC LR11 1 ;;
    BLT.S LR11 LR14 outer ;;
    HALT ;;
