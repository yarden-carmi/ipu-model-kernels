{% macro output(offset) %}
    MULT.RC.VE LR{{ offset }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if in0_d3 < 128 %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 {{ in0_d3 }} ; INC LR4 {{ 2 * in0_d3 }} ; INC LR5 {{ 3 * in0_d3 }} ;;
{% endif %}
loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ;;
{% if in0_d3 < 128 %}
    {{ output(0) }}
    {{ output(3) }}
{% if in0_d3 == 32 %}
    {{ output(4) }}
    {{ output(5) }}
{% endif %}
{% else %}
    {{ output(0) }}
{% endif %}
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
