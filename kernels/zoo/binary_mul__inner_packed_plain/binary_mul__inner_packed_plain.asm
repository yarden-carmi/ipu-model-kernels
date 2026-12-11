{% macro row(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
group_loop:
    {% if (out0_d3 * 4 + 127) // 128 <= 32 %}
    {% for i in range((out0_d3 * 4 + 127) // 128 - 1) %}
    {{ row(cr.full) }}
    {% endfor %}
    {% else %}
    SET LR4 CR0 ;;
chunk_loop:
    {{ row(cr.full) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunk_limit }} chunk_loop ;;
    {% endif %}
    {{ row(cr.tail) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group_loop ;;
    HALT ;;
