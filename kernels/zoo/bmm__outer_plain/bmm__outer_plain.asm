    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
head:
    SET LR8 CR0 ;;
row:
    SET LR9 LR1 ; SET LR10 LR2 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ADD LR9 LR9 {{ cr.astep }} ; ADD LR10 LR10 {{ cr.bstep }} ; DEC LR11 1 ; BEQ LR11 CR1 finish ;;
reduce:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;
    ADD LR9 LR9 {{ cr.astep }} ; ADD LR10 LR10 {{ cr.bstep }} ; DEC LR11 1 ; BNE LR11 CR1 reduce ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.m }} row_more ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.headstep }} ; ADD LR3 LR3 {{ cr.n }} ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR3 LR8 head ;;
    DEC LR3 128 ; INC LR2 1 ; B head ;;
row_more:
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR6 LR8 row ;;
    SET LR6 CR0 ; INC LR1 1 ; B row ;;
done:
    HALT ;;
