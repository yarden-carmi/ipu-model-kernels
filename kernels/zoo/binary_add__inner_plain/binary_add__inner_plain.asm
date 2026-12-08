{% macro add(mask, prefetch=true, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.operand }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR5 {{ cr.group_limit }} row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ; BLT.S {{ cr.group_limit }} CR0 final ;;
row:
{% for i in range((in0_d3 + 127) // 128) %}
    {{ add(cr.tail ~ '.L' if i == (in0_d3 + 127) // 128 - 1 else 'CR15.L', true, i == (in0_d3 + 127) // 128 - 1) }}
{% endfor %}
final:
{% for i in range((in0_d3 + 127) // 128) %}
    {{ add(cr.tail ~ '.L' if i == (in0_d3 + 127) // 128 - 1 else 'CR15.L', i != (in0_d3 + 127) // 128 - 1) }}
{% endfor %}
    HALT ;;
