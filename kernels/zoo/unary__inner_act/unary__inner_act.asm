    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ;;
    LD.LUT 1 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    SET LR1 CR0 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
    DEC LR3 1 ;;
loop:
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
    INC LR3 1 ;;
{% endif %}
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
