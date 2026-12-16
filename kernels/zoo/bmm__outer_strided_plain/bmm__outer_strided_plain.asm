    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 LR4 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
reduce:
    BEQ LR7 {{ cr.klast }} last ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR7 1 ; B reduce ;;
last:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; ADD LR4 LR4 {{ cr.s0_k }} ; INC LR3 1 ; BLT.S LR3 {{ cr.blast }} head ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.nlast }} column ;;
    HALT ;;
