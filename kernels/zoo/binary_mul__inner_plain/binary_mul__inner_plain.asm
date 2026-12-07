    LD.MULT R0 LR0 {{ cr.const0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VV LR0 R0 0 LR1 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if rows > 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.bound }} loop ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    HALT ;;
