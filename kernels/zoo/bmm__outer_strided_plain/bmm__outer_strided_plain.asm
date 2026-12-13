    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
column:
    SET LR3 CR0 ;;
tile:
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR6 CR0 ;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.tiles }} ; INC LR6 1 ;;
    BEQ LR6 {{ cr.k }} store ;;
    SET LR7 {{ cr.k }} ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    BEQ LR6 LR7 last_product ;;
    DEC LR7 1 ;;
inner:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.tiles }} ; INC LR5 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 inner ;;
last_product:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ;;
store:
    INC LR3 1 ;;
    BEQ LR3 {{ cr.tiles }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 1 ;;
    BLT.S LR1 LR9 column ;;
    HALT ;;
