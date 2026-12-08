{% macro product(mask, halt=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if halt %}; HALT{% endif %} ;;
{% endmacro %}
{% if blocks == 1 %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if rows > 1 %}
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.stream_end }} stream ;;
{% endif %}
    {{ product(cr.tail, true) }}
{% else %}
pixel:
    SET LR4 CR0 ;;
block:
    BGE.S LR4 {{ cr.block_end }} last ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ product(cr.mask) }}
    INC LR4 1 ; B block ;;
last:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ product(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.pixel_end }} pixel ;;
    HALT ;;
{% endif %}
