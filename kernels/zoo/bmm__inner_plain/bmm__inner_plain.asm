    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.end }}.H ; SET LR4 {{ cr.mh }}.H ;;
head:
    BLT.S LR3 LR15 head_ready ;;
    DEC LR3 128 ; INC LR2 1 ; B head ;;
head_ready:
    SET LR6 {{ cr.mh }}.L ;;
row:
    SET LR8 LR0 ; SET LR9 LR2 ; SET LR10 {{ cr.k }} ;;
    SET LR5 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR12 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR3 LR5 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
next:
    INC LR5 1 ; ADD LR9 LR9 {{ cr.strides }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR12 ;;
    BLT.S LR5 LR15 load_rhs ;;
    SET LR5 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
load_rhs:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR3 LR5 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; BNE LR10 CR1 next ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; ADD LR0 LR0 {{ cr.group }}.H ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR3 LR3 {{ cr.n }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.group }}.L ;;
    BLT.S LR1 {{ cr.end }}.L group ;;
    HALT ;;
