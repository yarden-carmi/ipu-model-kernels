    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
channel:
    ADD LR5 LR1 {{ cr.copyrows }} ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR1 LR5 copy ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR2 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
