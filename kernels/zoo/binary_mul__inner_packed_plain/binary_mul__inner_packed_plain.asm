    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR1 ;;
{% if out0_d0 * out0_d2 * ((out0_d1 * out0_d3 + 127) // 128) > 1 %}
loop:
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    INC LR0 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR1 ; BLT.S LR0 {{ cr.penultimate }} loop ;;
{% endif %}
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
