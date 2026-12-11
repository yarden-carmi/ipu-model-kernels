{# Each source lane becomes one output row. #}
{% macro scalar(branch='') %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.active }}.H {{ cr.qf_constant }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR4 1 ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.active }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SUB LR2 LR0 CR1 ;;
{% for chunk in range((in0_d1 + 127) // 128) %}
    SUB LR1 LR0 CR1 ; SET LR4 {{ cr.full_limit }} {% if chunk %}; INC LR3 1{% endif %} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.constant }} ;;
{% set count = 128 if chunk < in0_d1 // 128 else in0_d1 % 128 %}
{% if count > 1 %}
lane_{{ chunk }}:
    {{ scalar('BLT.S LR1 ' ~ (cr.full_limit if count == 128 else cr.tail_limit) ~ ' lane_' ~ chunk) }}
{% else %}
    {{ scalar() }}
{% endif %}
{% endfor %}
    HALT ;;
