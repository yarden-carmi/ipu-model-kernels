    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; INC LR13 128 ;;
    INC LR14 9 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR6 LR5 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{ cr.k }} ; SET LR11 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
dot:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    BNE LR11 CR0 accumulate ;;
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; B advance ;;
accumulate:
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
advance:
    INC LR7 1 ; INC LR9 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 finish ;;
    INC LR8 64 ;;
    BLT.S LR8 LR13 bgroup ;;
    SET LR8 CR0 ; INC LR6 1 ;;
bgroup:
    BNE LR9 LR14 achunk ;;
    SET LR9 CR0 ; SET LR8 CR0 ; INC LR6 1 ;;
achunk:
    BLT.S LR7 LR13 dot ;;
    SET LR7 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B dot ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    ADD LR5 LR5 {{ cr.bstep }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} batch ;;
    HALT ;;
