    LD.MULT R0 LR0 {{ cr.operand }} ; SET LR2 {{ cr.minus_one }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if out0_d0 * ((out0_d1 + 127) // 128) > 1 %}; INC LR1 1 ; BLT.S LR1 {{ cr.last }} loop ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    HALT ;;
