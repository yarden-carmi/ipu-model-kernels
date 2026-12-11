{% macro correction() %}
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(4) %} MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;; {% endfor %}
    {% for i in range(7) %} MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;; {% endfor %}
    {% for i in range(5) %} MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;; {% endfor %}
    SET LR8 CR1 ; LD.MULT R0 LR8 {{ cr.ones }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.MAX ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; INC LR5 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR7 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_ones }}.L {{ cr.ones }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD.FIRST ;;
    {% for i in range(5) %} MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;; {% endfor %}
    SET LR8 CR1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_ones }}.L {{ cr.ones }} LR8 ;;
row:
    SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR6 1 ; INC LR1 1 ;;
    BEQ LR6 {{ cr.chunks }} only_chunk ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.full }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
chunk:
    INC LR6 1 ; INC LR1 1 ;;
    BEQ LR6 {{ cr.chunks }} final_chunk ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.full }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR0 CR0 chunk ;;
final_chunk:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.last }}.L ;;
    BEQ LR0 CR0 row_done ;;
only_chunk:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.last }}.L ;;
row_done:
    INC LR3 1 ; INC LR2 1 ;;
    BEQ LR3 LR5 store_full ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
store_full:
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
