    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR13 CR0 ;;
spatial:
    SET LR8 LR12 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; INC LR8 1 ;;
dot:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.k_last }} dot ;;
    INC LR13 1 ;;
    BEQ LR13 {{ cr.pitch }} last_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; B spatial ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR11 1 ;;
    INC LR3 1 ;;
    ADD LR12 LR12 {{ cr.k }} ;;
    ADD LR12 LR12 {{ cr.k }} ;;
    INC LR12 2 ; BLT.S LR11 {{ cr.n }} channel ;;
    HALT ;;
