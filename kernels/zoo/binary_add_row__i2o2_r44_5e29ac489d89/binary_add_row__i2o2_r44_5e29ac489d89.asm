    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT R1 LR5 {{ cr.operand }} ;;
    INC LR5 1 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
column:
{% for i in range((in0_d2 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endfor %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.limit_lane }} column ;;
    BLT.S LR1 {{ cr.rows }} block ;;
    HALT ;;
