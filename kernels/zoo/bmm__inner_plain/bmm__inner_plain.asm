    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
group:
    SET LR4 CR0 ; SET LR5 LR2 ;;
head:
    SET LR6 {{ cr.m }} ;;
row:
    SET LR7 LR1 ; SET LR8 LR5 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.btiles }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
inner:
    INC LR9 1 ;;
    BLT.S LR9 LR15 loaded_a ;;
    SET LR9 CR0 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
loaded_a:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.btiles }} ; DEC LR10 1 ; BNE LR10 CR1 inner ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR1 LR1 {{ cr.atiles }} ; DEC LR6 1 ;;
    INC LR11 1 ; BNE LR6 CR0 row ;;
    ADD LR3 LR3 {{ cr.n }} ; INC LR4 1 ;;
    BLT.S LR3 LR15 head_check ;;
    SUB LR3 LR3 LR15 ; INC LR5 1 ;;
head_check:
    BLT.S LR4 {{ cr.heads }} head ;;
    ADD LR2 LR2 {{ cr.bgroup }} ; SET LR3 CR0 ; BNE LR11 {{ cr.outend }} group ;;
    HALT ;;
