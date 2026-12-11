    INC LR2 128 ;;
loop:
{% for j in range((out0_d3 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1 ;;
{% endfor %}
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
