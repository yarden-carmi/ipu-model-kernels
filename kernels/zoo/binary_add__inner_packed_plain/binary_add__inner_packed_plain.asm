{% set pack = [1, 128 // in0_d3] | max %}
{% macro row(offset) %}
    MULT.RC.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; {% if offset %}INC LR3 {{ in0_d3 }}{% else %}SET LR3 CR0{% endif %} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR5 CR0 ;;
loop:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% for i in range(pack) %}
    {{ row(i * in0_d3) }}
{% endfor %}
    INC LR5 1 ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
