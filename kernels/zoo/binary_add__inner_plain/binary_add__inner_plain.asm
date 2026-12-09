{% if in0_d0 == 1 and in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ {{ cr.last_row }} CR0 final ;;
fast:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate_row }} fast ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR3 LR4 ;;
{% if in0_d3 % 128 != 0 and in0_d3 > 128 %}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunks }} full ;;
    SET LR8 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR4 1 ; INC LR5 1 ; B done ;;
full:
{% endif %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d3 % 128 == 0 or in0_d3 > 128 %}CR15.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR4 1 ; INC LR5 1 ;;
{% if in0_d3 % 128 != 0 and in0_d3 > 128 %}
done:
{% endif %}
    BLT.S LR5 {{ cr.plane }} loop ;;
    SET LR5 CR0 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.plane_skip }} ;;
    BLT.S LR6 {{ cr.channels }} loop ;;
    SET LR6 CR0 ; ADD LR7 LR7 {{ cr.plane }} ; SET LR4 LR7 ;;
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
{% endif %}
