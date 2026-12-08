{# The input view and output layout have the same physical row order. #}
{% macro add_row(mask, prefetch, branch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %} {{ branch }} ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(cr.tail, true, '; BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row(cr.tail, false, '') }}
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for chunk in range((out0_d2 - 1) // 128) %}
    {{ add_row('CR15', true, '') }}
{% endfor %}
{% else %}
    SET LR2 CR0 ;;
full:
    {{ add_row('CR15', true, '; INC LR2 1 ; BLT.S LR2 ' ~ cr.chunk_penultimate ~ ' full') }}
{% endif %}
    {{ add_row(cr.tail, true, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.logical_penultimate ~ ' outer') }}
{% endif %}
    HALT ;;
