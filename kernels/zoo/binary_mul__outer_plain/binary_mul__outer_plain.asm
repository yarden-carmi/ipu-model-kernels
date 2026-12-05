{% macro step(i) %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 1 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if i == (in0_d1 + 127) // 128 - 1 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if i < (in0_d1 + 127) // 128 - 1 %}; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 {% else %}; BLT.S LR0 {{ cr.last }} loop {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; DEC LR3 1 ;;
loop:
    SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% for i in range((in0_d1 + 127) // 128) %}{{ step(i) }}{% endfor %}
    HALT ;;
