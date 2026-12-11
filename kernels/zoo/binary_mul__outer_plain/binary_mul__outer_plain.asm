{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer_loop:
{% if (out0_d1 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% for i in range((out0_d1 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if not loop.last %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% else %}; INC LR2 1 ; BLT.S LR2 {{ cr.outer_last }} outer_loop{% endif %} ;;
    {% endfor %}
{% else %}
    SET LR3 CR1 ;;
chunk_loop:
    {{ row(cr.full) }}
    INC LR3 1 ;; BLT.S LR3 {{ cr.chunks }} chunk_loop ;;
    {{ row(cr.tail) }}
{% endif %}
{% if (out0_d1 + 127) // 128 > 32 %}
    INC LR2 1 ;; BLT.S LR2 {{ cr.outer }} outer_loop ;;
{% endif %}
    HALT ;;
