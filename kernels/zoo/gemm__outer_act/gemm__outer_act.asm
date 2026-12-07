    SET LR0 CR0 ; SET LR1 {{ cr.startlane }} ; SET LR2 {{ cr.startrow }} ;;
    SET LR3 CR0 ; SET LR4 {{ cr.m }} ;;
    DEC LR3 1 ;;
row:
    SET LR5 CR0 ; SET LR6 {{ cr.blocks }} ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; SET LR7 LR2 ; SET LR8 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ; ADD LR7 LR7 {{ cr.pitch }} ;;
    DEC LR8 1 ;;
    BEQ LR8 CR0 final_reduce ;;
reduce:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ; ADD LR7 LR7 {{ cr.pitch }} ; DEC LR8 1 ; BNE LR8 CR1 reduce ;;
final_reduce:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ;;
    DEC LR6 1 ; BEQ LR6 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B block ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC.MODP2 LR1 CR1 7 ;;
    BNE LR1 CR0 nowrap ;;
    INC LR2 1 ;;
nowrap:
    DEC LR4 1 ; BNE LR4 CR1 row ;;
    HALT ;;
