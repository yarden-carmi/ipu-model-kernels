{% macro row(offset, reload) %}
    {% if reload %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;{% endif %}
    {% if offset %}SET LR5 CR0 ;;{% endif %}
    LD.MULT R1 LR4 {{ cr.operand }} ; {% if offset %}INC LR5 {{ offset }} ;{% else %}SET LR5 CR0 ;{% endif %} {% if reload %}INC LR1 1 ;{% endif %} ;;
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR3 CR0 ;;
loop:
    {% for i in range(4) %}
    {{ row((i * in0_d3) % 128, (i * in0_d3) % 128 == 0) }}
    {% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} loop ;;
    HALT ;;
