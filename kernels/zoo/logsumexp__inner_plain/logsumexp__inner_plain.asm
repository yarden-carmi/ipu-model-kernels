    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR7 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_ones }}.L {{ cr.ones }} LR0 ;;
    SET LR3 CR0 ;;
outer:
    SET LR1 LR3 ;;
    SET LR2 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; ADD LR1 LR1 {{ cr.blocks }} ;;
    INC LR2 1 ;;
    BEQ LR2 {{ cr.reduction }} store ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ADD LR1 LR1 {{ cr.blocks }} ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.reduction }} inner ;;
store:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    INC LR4 1 ;;
    ADD LR4 LR3 CR1 ;;
    BEQ LR4 {{ cr.blocks }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BEQ LR0 CR0 outer ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
