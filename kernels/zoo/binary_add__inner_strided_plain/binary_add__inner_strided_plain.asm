{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% else %}; HALT{% endif %} ;;
{% endmacro %}
    SET LR2 {{ cr.offset }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if numel > 128 %}
loop:
    {{ add_row('CR15.L', true) }}
{% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
