{# Read both operands in place; keep the broadcast row resident. #}
{% macro product(last=false, branch=false) %}
    MULT.RC.VV LR0 R0 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if not last %}; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 {% if branch %}; BLT.S LR5 {{ cr.limit }} plane{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR0 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    SET LR5 CR0 ; SUB LR6 LR4 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
plane:
    {{ product(branch=true) }}
{% endif %}
    {{ product(last=true) }}
    HALT ;;
