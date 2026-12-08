    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
plane:
    SET LR4 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.operand }} ; SET LR5 LR1 ;;
{% if in0_d3 > 128 and in0_d3 % 128 != 0 %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; BEQ LR6 {{ cr.last_chunk }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ; INC LR6 1 ; BLT.S LR4 {{ cr.operand_limit }} row ;;
    BLT.S LR1 {{ cr.row_limit }} plane ;;
    HALT ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ; SET LR6 CR0 ; BLT.S LR4 {{ cr.operand_limit }} row ;;
{% else %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.operand_limit }} row ;;
{% endif %}
    BLT.S LR1 {{ cr.row_limit }} plane ;;
    HALT ;;
