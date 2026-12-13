    # Read the input in the output's packed axis-2 layout. This avoids a
    # lane transpose from the producer's axis-3 layout for every output.
    # The folded broadcast operand has the same row order and is expanded
    # from the actual call's constant and dimensions. The setup and drain
    # words prime the loads and finish the final row.
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * ((in0_d3 + 3) // 4) * ((in0_d2 * 4 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.penultimate_row }} loop ;;
{% endif %}
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
