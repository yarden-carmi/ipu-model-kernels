    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR4 ;;
    INC LR5 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR5 ;;
    INC LR5 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR5 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR4 CR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_ones }}.L {{ cr.ones }} LR4 ;;
block:
    SET LR2 LR0 ; SET LR3 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
row:
    BEQ LR3 LR13 store ;;
    ADD LR2 LR2 LR12 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; BEQ LR4 LR4 row ;;
store:
    LD.MULT R0 LR4 {{ cr.ones }} ;;
    {% for i in range(5) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    MULT.VE LR4 {{ cr.eighth }} 0 LR4 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    INC LR1 1 ;;
    BEQ LR1 LR12 last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; BEQ LR4 LR4 block ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
