    SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR7 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_ones }}.L {{ cr.ones }} LR0 ;;
tile:
    SET LR2 LR1 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; ADD LR2 LR2 {{ cr.tiles }} ; INC LR3 1 ;;
    BGE.S LR3 {{ cr.reduction }} store ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ADD LR2 LR2 {{ cr.tiles }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.reduction }} row ;;
store:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    SET LR4 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    BEQ LR1 LR4 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.tiles }} tile ;;
    HALT ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
