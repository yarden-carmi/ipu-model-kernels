    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR3 128 ; INC LR6 128 ;;
    DEC LR4 1 ;;
{% for h in range(out0_d1) %}
    LD.MULT.CYCLIC LR2 {{ cr.in3 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST{% if h % 2 == 0 %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ;;
{% if h % 2 == 0 %}
    INC LR3 64 ;;
{% else %}
    SET LR3 LR6 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
    HALT ;;
