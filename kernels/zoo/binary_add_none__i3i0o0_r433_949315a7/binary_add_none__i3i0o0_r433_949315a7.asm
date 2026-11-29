    INC LR2 128 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
loop:
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR4 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.step }} ; SET LR5 LR1 ; INC LR1 1 ; BGE.S LR4 {{ cr.last }} boundary ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BEQ LR0 CR0 loop ;;
boundary:
    SET LR4 CR0 ; INC LR3 1 ; BGE.S LR1 {{ cr.rows }} final ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BEQ LR0 CR0 loop ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
