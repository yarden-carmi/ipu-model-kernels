    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
row:
    SET LR3 CR0 ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
{% set mask = cr.tail ~ '.L' if i == (out0_d2 + 127) // 128 - 1 else 'CR15.L' %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ;;
{% endfor %}
{% else %}
chunk:
    BEQ LR3 {{ cr.last }} last_chunk ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ; MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ;;
    BLT.S LR3 {{ cr.width }} chunk ;;
    B row_end ;;
last_chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
row_end:
{% endif %}
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
