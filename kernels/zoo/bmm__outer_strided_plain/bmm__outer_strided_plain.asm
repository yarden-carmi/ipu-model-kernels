    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
head:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR14 ;;
row:
    SET LR5 LR1 ; SET LR6 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR4 0 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; BEQ LR6 LR12 reduce_done ;;
reduce:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR10 reduce ;;
reduce_done:
    ACTIVATE.QUANTIZE identity {{ cr.dsout }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsout }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR9 row ;;
    ADD LR1 LR1 LR12 ; INC LR3 1 ; BLT.S LR3 LR8 head ;;
    HALT ;;
