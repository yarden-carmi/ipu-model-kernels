    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR5 ;;
{% for i in range(9) %}
    LD.MULT.CYCLIC LR0 {{ cr.in3 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1 ;;
    INC LR1 1 ; DEC LR0 1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 {{ i // 2 }} ; INC LR4 {{ 1 + 64 * (i % 2) }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR2 ;;
    MULT.RC.VE LR4 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR2 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    MULT.RC.VV LR5 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR0 {{ cr.in2 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1 ;;
    INC LR1 1 ;;
{% endfor %}
    HALT ;;
