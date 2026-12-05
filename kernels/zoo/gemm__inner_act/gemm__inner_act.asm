    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
pixel:
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 {{ cr.ochunks }} ;;
    DEC LR6 1 ;;
tile:
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ; SET LR8 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ; SET LR9 {{ cr.k }} ;;
reduce:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BEQ LR9 CR1 reduced ;;
    LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ; INC LR8 1 ; B reduce ;;
reduced:
    INC LR2 1 ; DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.width }} pixel ;;
    ADD LR1 LR1 {{ cr.k }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} row ;;
    HALT ;;
