    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR3 CR0 ;;
column:
    SET LR4 CR0 ; SET LR5 LR2 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    INC LR5 1 ; BEQ LR4 {{ cr.s0_k }} store ;;
inner:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    INC LR5 1 ; BLT.S LR4 {{ cr.s0_k }} inner ;;
store:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.s0_n }} column ;;
    ADD LR2 LR2 {{ cr.s0_k }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_b }} head ;;
    HALT ;;
