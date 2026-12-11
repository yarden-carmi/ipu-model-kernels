{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.ones }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(4) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.floor }} LR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
row:
    SET LR5 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.chunks }} first_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR4 {{ cr.full }}.L ;;
reduce:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.chunks }} last_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR4 {{ cr.full }}.L ;;
    BEQ CR0 CR0 reduce ;;
first_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR4 {{ cr.tail }}.L ; BEQ CR0 CR0 next ;;
last_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR4 {{ cr.tail }}.L ;;
next:
    INC LR4 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.columns }} finish ;;
    BNE LR4 LR15 row ;;
finish:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(6) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.floor }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BEQ LR3 {{ cr.columns }} final_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR4 CR0 ; BEQ CR0 CR0 row ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.otail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
