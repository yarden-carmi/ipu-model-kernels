{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
    {{ row(cr.tail if loop.last else cr.full) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
inner:
    {{ row(cr.full) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunks_last }} inner ;;
    {{ row(cr.tail) }}
{% endif %}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
