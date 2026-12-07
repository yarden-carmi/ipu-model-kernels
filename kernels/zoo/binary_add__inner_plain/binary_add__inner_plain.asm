{# A physical row holds a group of adjacent logical rows in both operands.
   Advance LR1 for the prefetch, keeping the packed store offset in LR4. #}
{% macro add_input() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; ADD LR4 LR1 CR0 ; INC LR1 1 ;;
{% endmacro %}
{% macro finish_sum(mask) %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{% endmacro %}
{% macro prefix() %}
{% for i in range((in0_d2 + 127) // 128 - 1) %}
    {{ add_input() }}
    {{ finish_sum(cr.tail) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR2 128 ; BEQ {{ cr.before_final }} CR0 final ;;
plane:
    {{ prefix() }}
    {{ add_input() }}
    {{ finish_sum(cr.last_tail) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR0 ; BLT.S LR1 {{ cr.before_final }} plane ;;
final:
    {{ prefix() }}
    {{ add_input() }}
    {{ finish_sum(cr.last_tail) }} ;;
    HALT ;;
