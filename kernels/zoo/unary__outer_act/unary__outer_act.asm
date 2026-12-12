    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ; DEC LR2 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
position:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    SET LR5 CR0 ; SET LR6 CR1 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
chunk:
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_chunk }} chunk ;;
    DEC LR2 1 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.positions }} position ;;
    HALT ;;
