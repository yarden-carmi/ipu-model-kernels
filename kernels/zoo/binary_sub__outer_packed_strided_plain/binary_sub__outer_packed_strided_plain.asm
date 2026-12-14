{% macro row(mask, prefetch, branch='') %}
        MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
        MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if branch %}; BLT.S LR1 {{ cr.penultimate }} loop{% endif %}{% endif %} ;;
{% endmacro %}
{% set nrows = (out0_d1 + 63) // 64 %}
        SET LR1 CR0 ;;
        LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if nrows <= 32 %}
{% for i in range(nrows - 1) %}
        {{ row(cr.mask, true) }}
{% endfor %}
{% else %}
loop:
        {{ row(cr.mask, true, true) }}
{% endif %}
        {{ row(cr.tail, false) }}
        HALT ;;
