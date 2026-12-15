    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR9 1 ; INC LR10 128 ; SET LR13 CR0 ; LD.MASK LR0 {{ cr.masks }} ;;
plane:
{% if in0_d3 == 32 or in0_d3 == 64 %}
{% for group in range((in0_d2 + 8) // 9) %}
{% set count = [9, in0_d2 - group * 9] | min %}
{% set perrow = 128 // in0_d3 %}
{% macro part(slot, first) %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR10 ; INC LR1 {{ 128 - slot * in0_d3 }} ;;
    MULT.RC.VE LR1 CR1 {{ slot }} LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR8 1 ;;
{% endmacro %}
{% for row in range(8) %}
{% set start = row * perrow %}
{% set n = [perrow, [0, count - start] | max] | min %}
{% for slot in range(n) %}{{ part(slot, loop.first) }}{% endfor %}
{% if n %}
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 7 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n == perrow %}CR15.L{% elif n == 3 %}{{ cr.planes }}.H{% elif n == 2 %}{{ cr.penultimate_row }}.H{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% else %}
    INC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endif %}
{% endfor %}
{% endfor %}
    INC LR13 1 ; BLT.S LR13 {{ cr.planes }}.L plane ;;
{% else %}
    HALT ;;
{% endif %}
    HALT ;;
