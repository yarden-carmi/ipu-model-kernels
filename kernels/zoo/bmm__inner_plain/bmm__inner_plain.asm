    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.b }} ; SET LR10 CR0 ;;
    SET LR11 {{ cr.heads }} ; SET LR12 CR0 ;;
head:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 LR0 ; SET LR7 LR1 ; SET LR8 {{ cr.chunks }} ;;
    SET LR9 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR10 ; INC LR6 1 ;;
    MULT.RC.VE LR2 LR9 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 {{ cr.bc }} ;;
reduce:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR10 ;;
    MULT.RC.VE LR2 LR9 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 {{ cr.bc }} ; INC LR9 1 ; BLT.S LR9 LR14 reduce ;;
    DEC LR8 1 ; BEQ LR8 CR1 store ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR9 CR0 ;;
    INC LR6 1 ; DEC LR9 1 ; B reduce ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR0 LR0 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR2 LR2 {{ cr.n }} ; DEC LR4 1 ; DEC LR11 1 ; BEQ LR4 CR1 done ;;
    BNE LR11 CR0 same_group ;;
    ADD LR12 LR12 LR13 ; SET LR2 CR0 ; SET LR11 {{ cr.heads }} ;;
    SET LR1 LR12 ; B head ;;
same_group:
    BLT.S LR2 {{ cr.limit }} head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
