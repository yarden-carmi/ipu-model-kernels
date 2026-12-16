    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 1 ;;
    INC LR8 1 ;;
    INC LR8 1 ;;
aloop:
    SET LR9 CR0 ;;
    INC LR9 1 ;;
    INC LR9 1 ;;
    INC LR9 1 ;;
bloop:
    SET LR1 LR3 ; ADD LR5 LR4 {{ cr.blk }} ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 3 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR5 row ;;
    DEC LR9 1 ;;
    BNE LR9 CR0 bloop ;;
    INC LR3 1 ;;
    DEC LR8 1 ;;
    BNE LR8 CR0 aloop ;;
    HALT ;;
