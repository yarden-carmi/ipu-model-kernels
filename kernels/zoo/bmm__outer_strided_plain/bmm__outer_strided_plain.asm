{# Stream the K rows of both inputs, broadcasting each RHS lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ;;
column:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR4 ; SET LR6 LR3 ; SET LR7 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR5 LR5 {{ cr.tiles }} ; ADD LR6 LR6 {{ cr.ntiles }} ; DEC LR7 1 ;;
    BEQ LR7 CR0 store ;;
reduce:
    LD.MULT R0 LR6 {{ cr.in1 }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.tiles }} ; ADD LR6 LR6 {{ cr.ntiles }} ; BNE LR7 CR0 reduce ;;
store:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    INC LR8 1 ;;
    BEQ LR8 {{ cr.n }} done ;;
    SET LR9 CR1 ;;
    INC LR9 127 ;;
    BLT.S LR2 LR9 column ;;
    SET LR2 CR0 ; INC LR3 1 ; B column ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
done:
    HALT ;;
