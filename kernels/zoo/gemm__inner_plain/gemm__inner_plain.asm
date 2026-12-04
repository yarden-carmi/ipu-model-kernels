    SET LR0 CR0 ; SET LR1 {{ cr.r1 }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 {{ cr.height }} ;;
    DEC LR4 1 ;;
row:
    SET LR5 CR0 ; SET LR9 {{ cr.channels }} ;;
channel:
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR6 LR3 ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; DEC LR7 1 ;;
tap:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BLT.S LR7 {{ cr.last }} tap ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    ADD LR3 LR3 {{ cr.k }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
