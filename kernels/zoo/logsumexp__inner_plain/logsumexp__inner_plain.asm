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
    SET LR2 CR0 ;;
tile:
    SET LR1 LR2 ; SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.chunks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    BEQ LR3 {{ cr.reduction }} finish ;;
reduce:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.chunks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BNE LR3 {{ cr.reduction }} reduce ;;
finish:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(6) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.floor }} ;;
    BEQ LR2 {{ cr.last }} final_store ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 tile ;;
final_store:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.otail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
