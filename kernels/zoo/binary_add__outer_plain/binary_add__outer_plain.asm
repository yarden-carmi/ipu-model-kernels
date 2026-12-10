{% macro row(next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} rows{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * out0_d3 > 1 %}
rows:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
