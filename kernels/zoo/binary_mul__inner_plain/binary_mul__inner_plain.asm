{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
outer:
{% for i in range((out0_d2 + 127) // 128) %}
    {{ row(cr.tail if loop.last else cr.full) }}
{% endfor %}
{% if out0_d0 * out0_d1 > 1 %}
    BLT.S LR1 {{ cr.rows }} outer ;;
{% endif %}
{% else %}
outer:
    SET LR4 CR0 ;;
chunk:
    {{ row(cr.full) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.penultimate_chunk }} chunk ;;
    {{ row(cr.tail) }}
    BLT.S LR1 {{ cr.rows }} outer ;;
{% endif %}
    HALT ;;
