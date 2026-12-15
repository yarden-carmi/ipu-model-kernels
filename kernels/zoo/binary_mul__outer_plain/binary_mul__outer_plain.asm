    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
{% if (out0_d1 + 127) // 128 <= 32 %}
{% macro fast_block(last) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.lastpixel }} pixel_fast{% else %}; INC LR4 1{% endif %} ;;
{% endmacro %}
pixel_fast:
    SET LR4 CR0 ;;
{% for b in range((out0_d1 + 127) // 128) %}
    {{ fast_block(loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
pixel:
    SET LR4 CR0 ;;
block:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR4 {{ cr.lastblock }} last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR4 1 ; B block ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastpixel }} pixel ;;
    HALT ;;
{% endif %}
