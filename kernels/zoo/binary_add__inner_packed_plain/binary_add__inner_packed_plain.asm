{% macro pair(prefetch) %}
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.operand }} ; SET LR6 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.operand }} ;;
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6{% if prefetch %} ; INC LR4 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.penultimate_row }} loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    INC LR5 64 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    BEQ {{ cr.last_row }} CR0 final ;;
loop:
    {{ pair(true) }}
final:
    {{ pair(false) }}
    HALT ;;
