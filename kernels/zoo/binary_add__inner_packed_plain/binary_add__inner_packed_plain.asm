{% macro add_input() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; ADD LR4 LR1 CR0 ; INC LR1 1 ;;
{% endmacro %}
{% macro finish() %}
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if operand_rows > 32 %}; BEQ {{ cr.last_row }} CR0 plane_tail{% endif %} ;;
{% if operand_rows <= 32 %}
{% for r in range(operand_rows - 1) %}
    {{ add_input() }}
    {{ finish() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
{% endfor %}
{% else %}
row:
    {{ add_input() }}
    {{ finish() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate_row }} row ;;
{% endif %}
plane_tail:
    {{ add_input() }}
    {{ finish() }} ; BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
