    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
{% if in0_d0 <= 2 or in0_d0 % 2 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 final ;;
fast:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d0 % 2 == 0 %}CR15.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate_row }} fast ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d0 % 2 == 0 %}CR15.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
{% if in0_d0 % 2 == 0 %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
{% elif in0_d0 == 1 %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
{% else %}
    INC LR3 1 ; BEQ LR3 {{ cr.chunks }} partial ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
    HALT ;;
partial:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR3 CR0 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
{% endif %}
{% endif %}
    HALT ;;
