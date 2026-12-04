    SET LR7 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SET LR4 CR0 ;;
batch:
    SET LR6 LR12 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR10 1 ; INC LR11 1 ; INC LR13 1 ;;
    ADDBI LRD0 1 ; ADDBI LRD2 1 ; INC LR14 1 ;;
    BEQ LR10 {{ cr.in0_d1 }} next_pixel ;;
    BLT.S LR14 {{ cr.c128 }} gathered_one ;;
    INC LR6 1 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR14 CR0 ; B gathered_one ;;
next_pixel:
    SET LR10 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR14 CR0 ;;
    ADD LR6 LR6 {{ cr.pixelstep }} ;;
gathered_one:
    BEQ LR13 {{ cr.perbatch }} end_row ;;
    BLT.S LR11 {{ cr.c128 }} gather ;;
end_row:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BEQ LR13 {{ cr.perbatch }} last_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR8 1 ; ADD LR12 LR12 {{ cr.blocks }} ;;
    BLT.S LR8 {{ cr.out0_d0 }} batch ;;
    HALT ;;
