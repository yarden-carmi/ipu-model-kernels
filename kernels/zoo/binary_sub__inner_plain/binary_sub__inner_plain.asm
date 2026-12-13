{% macro row(prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if branch %}; BLT.S LR1 {{ cr.penultimate }} loop{% endif %}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% set rows = out0_d0 * out0_d1 * out0_d2 %}
{% if rows <= 32 %}
{% for i in range(rows - 1) %}
    {{ row(true) }}
{% endfor %}
{% else %}
loop:
    {{ row(true, true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
