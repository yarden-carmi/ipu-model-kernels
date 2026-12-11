    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.minusone }} ;;
    SET LR3 {{ cr.rows }} ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 {{ cr.minusone }} ; SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR7 {{ cr.minusone }} ; SET LR8 {{ cr.a_in }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 bias ;;
mac:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; DEC LR8 1 ;;
    BNE LR8 CR0 mac ;;
bias:
    LD.MULT.CYCLIC LR5 {{ cr.bias }} LR0 ; INC LR5 1 ; DEC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ LR6 CR0 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 row ;;
    HALT ;;
