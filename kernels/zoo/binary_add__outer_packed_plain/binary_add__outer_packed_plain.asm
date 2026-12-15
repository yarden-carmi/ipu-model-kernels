{% if broadcast == 'scalar' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R1 LR0 {{ cr.operand }} ;;
    INC LR2 128 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 1 ;;
{% if in0_d1 * in0_d2 * ((in0_d3 + 63) // 64) * ((in0_d0 * 64 + 127) // 128) > 1 %}
loop:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.loop_limit }} loop ;;
{% endif %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ {{ cr.last_row }} CR0 final ;;
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.loop_limit }} loop ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    HALT ;;
