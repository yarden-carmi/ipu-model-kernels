    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ;;
channel:
    LD.MULT R1 LR1 {{ cr.w }} ;;
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.w }} ; SET LR9 {{ cr.rows }} ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
pixel:
    SET LR3 CR0 ; SET LR4 LR2 ; SET LR5 {{ cr.k }} ;;
    DEC LR3 1 ; SUB LR4 LR4 {{ cr.rows }} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
dot:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.rows }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR1 dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; INC LR2 1 ; DEC LR9 1 ; BNE LR9 CR1 pixel ;;
    SET LR2 CR0 ; INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.n }} channel ;;
    HALT ;;
