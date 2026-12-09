{% macro add(last) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.operand }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if 2 * in0_d3 <= 128 %}{{ cr.tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.penultimate_row }} row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 1) // 2) * ((2 * in0_d3 + 127) // 128) > 1 %}
row:
    {{ add(false) }}
{% endif %}
    {{ add(true) }}
