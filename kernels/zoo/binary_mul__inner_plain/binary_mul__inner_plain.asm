    LD.MULT R0 LR0 {{ cr.constant }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if rows > 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR1 {{ cr.last }} loop_load ;;
    HALT ;;
loop_load:
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B loop ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
{% endif %}
