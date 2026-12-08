    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
channel:
    SET LR8 CR0 ; SET LR9 LR6 ;;
batch:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (in0_d2 * in0_d3 + 127) // 128 > 1 %}
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR9 ; INC LR1 1 ; INC LR9 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR3 {{ cr.plane_limit }} row ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR9 ; INC LR1 1 ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR9 LR9 {{ cr.batch_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_limit }} batch ;;
    ADD LR6 LR6 {{ cr.plane }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channel_limit }} channel ;;
    HALT ;;
