    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if rows > 1 %}
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR1 {{ cr.last }} loop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
