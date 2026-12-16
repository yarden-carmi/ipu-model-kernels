{% if out0_d2 == 1 %}
    SET LR0 CR0 ;;
    LD.MULT R1 LR0 {{ cr.in1 }} ;;
{% endif %}
{% for h in range(out0_d1) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR1 {{ h // 2 }} ; INC LR2 {{ h }} ; INC LR4 {{ 1 + 64 * (h % 2) }} ;;
    INC LR5 {{ h }} ; INC LR6 {{ 2 * h }} ; INC LR7 {{ 2 * h + 1 }} ;;
row_{{ h }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    {% if out0_d2 != 1 %}
    LD.MULT R1 LR3 {{ cr.in1 }} ;;
    {% endif %}
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in3 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR1 LR1 {{ cr.chunks }} ; ADD LR2 LR2 {{ cr.out0_d1 }} ; ADD LR5 LR5 {{ cr.out0_d1 }} ;;
    ADD LR6 LR6 {{ cr.out0_d1 }} ; ADD LR7 LR7 {{ cr.out0_d1 }} ; INC LR3 1 ;;
    ADD LR6 LR6 {{ cr.out0_d1 }} ; ADD LR7 LR7 {{ cr.out0_d1 }} ;;
    BLT.S LR3 {{ cr.out0_d2 }} row_{{ h }} ;;
{% endfor %}
    HALT ;;
