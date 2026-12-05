    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
head:
    SET LR4 CR0 ;;
row:
    SET LR5 LR1 ; SET LR6 LR2 ; SET LR7 {{ cr.pairs }}.L ;;
    SET LR8 LR4 ; DEC LR6 1 ;;
    ADD LR9 LR4 {{ cr.pairs }}.H ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 finish ;;
loop:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; DEC LR7 1 ; BGT.S LR7 CR1 loop ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.dims }}.L row ;;
    ADD LR1 LR1 {{ cr.pairs }}.L ; ADD LR2 LR2 {{ cr.dims }}.H ; DEC LR10 1 ;;
    BGT.S LR10 CR0 head ;;
    HALT ;;
