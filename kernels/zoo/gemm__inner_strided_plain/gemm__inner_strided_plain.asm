    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR14 {{ cr.slot }} ;;
channel:
    SET LR3 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
row:
    LD.MULT R1 LR1 {{ cr.w }} ; SET LR6 LR1 ; SET LR8 LR12 ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; SET LR9 {{ cr.k }} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    LD.MULT R0 LR6 {{ cr.w }} ;;
dot:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR13 LR15 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; INC LR15 1 ; ADD LR8 LR8 {{ cr.pitch }} ;;
    BEQ LR9 CR0 dot_end ;;
    BLT.S LR15 {{ cr.last }} dot ;;
    INC LR6 1 ; SET LR15 CR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} ;;
    DEC LR15 1 ; B dot ;;
dot_end:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR3 1 ; INC LR13 32 ;;
    INC LR4 1 ;;
    BLT.S LR13 {{ cr.slot }} no_wrap ;;
    SET LR13 CR0 ; INC LR12 1 ;;
no_wrap:
    BLT.S LR3 {{ cr.outrows }} row ;;
    ADD LR1 LR1 {{ cr.wstride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.channels }} channel ;;
    HALT ;;
