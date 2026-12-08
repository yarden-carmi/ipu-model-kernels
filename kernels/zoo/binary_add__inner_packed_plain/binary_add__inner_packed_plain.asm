{% macro add(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.operand }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SUB LR4 LR0 CR1 ;;
plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.operand_rows }} CR1 plane_tail ;;
row:
    {{ add('CR15.L', true) }}
plane_tail:
    {{ add(cr.tail ~ '.L', false) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_input }} plane ;;
    HALT ;;
