{% macro add_row(mask, next='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ next }} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
flat:
    {{ add_row('CR15', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR1 ' ~ cr.penultimate ~ ' flat') }}
{% endif %}
    {{ add_row('CR15') }}
{% else %}
outer:
{% if (out0_d2 - 1) // 128 <= 32 %}
{% for i in range((out0_d2 - 1) // 128) %}
    {{ add_row('CR15', '; LD.MULT R0 LR1 ' ~ cr.in0) }}
{% endfor %}
{% else %}
    SET LR2 CR0 ;;
chunk:
    {{ add_row('CR15', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; INC LR2 1 ; BLT.S LR2 ' ~ cr.chunks_last ~ ' chunk') }}
{% endif %}
    {{ add_row(cr.tail, '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.outer_last ~ ' outer') }}
{% endif %}
    HALT ;;
