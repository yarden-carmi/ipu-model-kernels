    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R1 LR0 {{ cr.scale }} ;;
    SET LR3 CR0 ;;
    INC LR3 128 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% macro first() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.operand }} ; SET LR4 LR1 ;;
{% endmacro %}
{% macro second(prefetch=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {% if branch %}; BLT.S LR2 LR6 loop{% endif %} ;;
{% endmacro %}
plane:
    BEQ LR2 {{ cr.plane_last }} plane_end ;;
loop:
    {{ first() }}
    {{ second(true, true) }}
plane_end:
    BEQ LR1 LR5 final ;;
    {{ first() }}
    {{ second(true) }}
    SET LR2 CR0 ; B plane ;;
final:
    {{ first() }}
    {{ second() }}
    HALT ;;
