    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
row:
{% if in0_d3 // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR0 ;;
{% for i in range(in0_d3 // 128) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_chunk }} chunk ;;
{% endif %}
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
