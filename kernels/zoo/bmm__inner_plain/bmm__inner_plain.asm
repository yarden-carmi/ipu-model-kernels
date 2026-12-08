    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    DEC LR9 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ;;
head:
    SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR1 ; ADD LR6 LR2 LR4 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.k }} store ;;
reduce:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR8 LR9 reload ;;
continue:
    BLT.S LR7 {{ cr.k }} reduce ;;
store:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.astride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    B tile ;;
reload:
    SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    INC LR5 1 ;;
    B continue ;;
