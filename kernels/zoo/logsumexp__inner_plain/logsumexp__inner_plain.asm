    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR6 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR6 ;;
    INC LR6 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR6 ;;
    INC LR6 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR6 ;;
    INC LR6 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR6 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_ones }}.L {{ cr.ones }} LR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR7 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.full }}.L ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR7 1 ;;
    BEQ LR7 LR12 last_chunk ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.full }}.L ; BEQ LR0 LR0 chunk ;;
last_chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.input_tail }}.L ; INC LR4 1 ;;
    INC LR3 1 ;;
    BEQ LR3 LR14 store ;;
    BLT.S LR4 LR15 row ;;
store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_ones }}.L {{ cr.maxima }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.maxima }} ;;
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(6) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(2) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    LD.MULT R0 LR0 {{ cr.maxima }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_ones }}.L ; ACC.MAX ;;
    BEQ LR4 LR15 final ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR3 CR0 ; BEQ LR0 LR0 row ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
