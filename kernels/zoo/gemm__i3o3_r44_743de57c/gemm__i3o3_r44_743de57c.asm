    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.in0_d0 }} ;;
    DEC LR4 1 ;;
batch:
    SET LR6 {{ cr.n }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ;;
channel:
    SET LR9 {{ cr.spatial }} ; SET LR10 LR3 ;;
row:
    SET LR11 LR10 ; SET LR12 LR7 ; SET LR13 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.b }} ;;
    DEC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ; INC LR12 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ; INC LR12 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.spatial }} ; DEC LR13 1 ; BNE LR13 CR1 dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR10 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    SET LR7 LR12 ; INC LR8 2 ; DEC LR6 1 ;;
    BNE LR6 CR0 channel ;;
    SUB LR3 LR11 {{ cr.spatial }} ; DEC LR5 1 ;;
    INC LR3 1 ;;
    BNE LR5 CR0 batch ;;
    HALT ;;
