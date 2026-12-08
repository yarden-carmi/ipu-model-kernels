    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    INC LR1 128 ; SET LR13 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
xloop:
    SET LR3 LR2 ; SET LR14 CR11 ;;
    DEC LR14 1 ;;
    BNE LR10 CR0 xodd ;;
    BEQ LR7 CR0 xready ;;
    DEC LR3 1 ; BEQ CR0 CR0 xready ;;
xodd:
    BEQ LR7 LR14 xready ;;
    INC LR3 1 ;;
xready:
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
yloop:
    SET LR5 LR4 ; SET LR14 CR10 ;;
    DEC LR14 1 ;;
    BNE LR11 CR0 yodd ;;
    BEQ LR8 CR0 yready ;;
    SUB LR5 LR5 CR9 ; BEQ CR0 CR0 yready ;;
yodd:
    BEQ LR8 LR14 yready ;;
    ADD LR5 LR5 CR9 ;;
yready:
    ADD LR9 LR12 LR4 ;;
    ADD LR9 LR9 LR2 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.k9 }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR12 LR4 ;;
    ADD LR9 LR9 LR3 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.k3 }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR12 LR5 ;;
    ADD LR9 LR9 LR2 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.k3 }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR12 LR5 ;;
    ADD LR9 LR9 LR3 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.k1 }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR8 1 ;;
    INC LR13 1 ;;
    INC.MODP2 LR11 CR1 1 ;;
    BNE LR11 CR0 ynext ;;
    ADD LR4 LR4 CR9 ;;
ynext:
    BLT.S LR8 CR10 yloop ;;
    INC LR7 1 ; INC.MODP2 LR10 CR1 1 ;;
    BNE LR10 CR0 xnext ;;
    INC LR2 1 ;;
xnext:
    BLT.S LR7 CR11 xloop ;;
    ADD LR12 LR12 CR12 ;;
    BLT.S LR13 LR15 batch ;;
    HALT ;;
