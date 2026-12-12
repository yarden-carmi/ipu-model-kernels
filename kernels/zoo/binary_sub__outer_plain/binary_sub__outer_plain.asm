{% macro row(prefetch, mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% if out0_d0 <= 128 or out0_d0 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 * out0_d2 * ((out0_d0 + 127) // 128) > 1 %}
loop:
    {{ row(true, cr.tail) }}
{% endif %}
    {{ row(false, cr.tail) }}
{% else %}
outer:
    SET LR2 CR0 ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ row(false, cr.full) }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.chunk_limit }} inner ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ row(false, cr.tail) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.outer_limit }} outer ;;
{% endif %}
    HALT ;;
