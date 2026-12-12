{% macro add_row(prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR1 {{ cr.rows }} loop{% endif %} ;;
{% endmacro %}
    SET LR2 {{ cr.step }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (numel + 127) // 128 <= 32 %}
{% for i in range((numel + 127) // 128 - 1) %}
    {{ add_row(true) }}
{% endfor %}
{% else %}
loop:
    {{ add_row(true, true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
