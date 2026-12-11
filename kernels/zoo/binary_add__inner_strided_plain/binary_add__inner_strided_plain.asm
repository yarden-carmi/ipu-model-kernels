{% for c in range(in0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
{% for j in range(c) %}
    INC LR1 1 ; ADD LR2 LR2 {{ cr.plane }} ; ADD LR3 LR3 {{ cr.plane }} ;;
    ADD LR3 LR3 {{ cr.plane }} ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop_{{ c }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; ADD LR4 LR3 {{ cr.plane }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 {{ in0_d1 }} ; INC LR2 1 ; INC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.last }} loop_{{ c }} ;;
{% endfor %}
    HALT ;;
