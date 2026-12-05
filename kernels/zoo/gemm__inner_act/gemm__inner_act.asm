    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 {{ cr.rows }} ;;
row:
    SET LR6 CR0 ; SET LR7 {{ cr.ochunks }} ;;
    DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR9 {{ cr.k }} ; SET LR4 CR0 ; DEC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
reduce:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ;;
    BEQ LR9 CR0 reduced ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR0 ; INC LR6 1 ;;
    BLT.S LR4 {{ cr.lanes }} reduce ;;
    SET LR4 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ; B reduce ;;
reduced:
    INC LR2 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.ichunks }} ; DEC LR3 1 ;;
    BNE LR3 CR0 row ;;
    HALT ;;
