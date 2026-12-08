{% macro row(ds, prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; BLT.S LR1 {{ cr.branch_limit }} block {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_block }} CR0 final ;;
block:
{% for i in range((in0_d2 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if i == (in0_d2 + 127) // 128 - 1 else 'CR15.L', true, i == (in0_d2 + 127) // 128 - 1) }}
{% endfor %}
final:
{% for i in range((in0_d2 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if i == (in0_d2 + 127) // 128 - 1 else 'CR15.L', i != (in0_d2 + 127) // 128 - 1) }}
{% endfor %}
    HALT ;;
