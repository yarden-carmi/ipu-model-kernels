    SET LR2 {{ cr.oddrow }} ; SET LR6 {{ cr.oddlane }} ; SET LR7 {{ cr.oddlane }} ;;
    INC LR7 1 ; INC LR8 1 ;;
outer:
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    MULT.EE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R1 LR2 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.step }} ; ADD LR2 LR2 {{ cr.step }} ;;
    INC LR3 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.pairlimit }} loop_load ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR9 LR4 ; INC LR4 1 ; BLT.S LR4 {{ cr.rows }} outer ;;
    HALT ;;
loop_load:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 CR0 loop ;;
