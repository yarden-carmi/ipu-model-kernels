    SET LR0 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.ones }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
chunk:
    SET LR2 LR1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; ADD LR2 LR2 LR12 ; INC LR3 1 ;;
    BEQ LR3 LR13 finish ;;
reduce:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ADD LR2 LR2 LR12 ; INC LR3 1 ;;
    BLT.S LR3 LR13 reduce ;;
finish:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.sixteenth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    SET LR4 LR12 ;;
    DEC LR4 1 ;;
    BEQ LR1 LR4 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 next ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
    INC LR1 1 ;;
    BLT.S LR1 LR12 chunk ;;
    HALT ;;
