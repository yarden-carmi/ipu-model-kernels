{# Extract every other element in each heads-view segment, round the first
   product in scratch, then add and write the second stack plane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; INC LR2 1 ;;
    INC LR5 128 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for h in range(out0_d1) %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if h // 2 %}INC LR3 {{ h // 2 }} ;;{% endif %}
    {% if h % 2 == 0 %}LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ;;{% endif %}
    INC LR4 {{ (h % 2) * 64 + 129 }} ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in3 }} LR0 ; DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR1 1 ; INC LR2 3 ;;
{% endfor %}
    HALT ;;
