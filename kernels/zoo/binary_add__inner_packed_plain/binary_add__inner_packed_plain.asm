{% macro row(mask, first, next) %}
{% if first %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 {% if next %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro group(n, tail) %}
{% set count = (n * out0_d3 + 127) // 128 %}
{% set total = (9 * out0_d3 + 127) // 128 %}
{% for i in range(total) %}
{{ row(cr.m0 if i < count - 1 else (tail if i == count - 1 else cr.zero), i == 0, i < total - 1) }}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR6 {{ cr.minus_one }} ;;
plane:
{% if out0_d2 >= 9 %}
{% if out0_d2 // 9 <= 32 and (out0_d2 // 9) * ((9 * out0_d3 + 127) // 128) <= 64 %}
{% for i in range(out0_d2 // 9) %}
    {{ group(9, cr.full_tail) }}
{% endfor %}
{% else %}
    SET LR7 CR0 ;;
groups:
    {{ group(9, cr.full_tail) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.group_count }} groups ;;
{% endif %}
{% endif %}
{% if out0_d2 % 9 %}
    {{ group(out0_d2 % 9, cr.last_tail) }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.plane_count }} plane ;;
    HALT ;;
