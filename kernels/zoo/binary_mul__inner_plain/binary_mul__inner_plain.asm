{% macro row(next) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if next %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop {% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if out0_d0 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    HALT ;;
