{% macro group(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 2 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR4 2 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% else %}; HALT{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% if in0_d0 * in0_d1 * in0_d2 > 1 %}
loop:
    {{ group(true) }}
{% endif %}
    {{ group(false) }}
