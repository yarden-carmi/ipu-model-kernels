    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ;;
    LD.LUT 1 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ; SET LR3 {{ cr.minus_one }} ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.mask }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if rows > 1 %}
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR3 {{ cr.bound }} loop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; HALT ;;
