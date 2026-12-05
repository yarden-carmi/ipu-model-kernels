    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 128 ; INC LR4 64 ; INC LR5 192 ;;
    DEC LR2 1 ;;
plane:
    SET LR6 CR0 ;;
    DEC LR6 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.operand }} LR3 ; INC LR1 1 ; INC LR6 1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if i < 31 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %};;
{% endfor %}
    BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
