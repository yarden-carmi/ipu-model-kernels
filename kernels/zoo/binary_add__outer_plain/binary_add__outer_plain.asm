{% macro step(i, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == 'tail' else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR5 ; ADD LR5 LR5 {{ cr.chunks }} {% if prefetch %}; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR6 {{ cr.col_bound }} column{{ i }}{% endif %} ;;
{% endmacro %}
{% macro chunk(i) %}
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; SET LR5 LR1 ; SET LR6 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
column{{ i }}:
    {{ step(i, true) }}
{% endif %}
    {{ step(i, false) }}
    INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ;;
{% if out0_d1 > 128 %}
chunks_loop:
    {{ chunk('full') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunk_bound }} chunks_loop ;;
{% endif %}
    {{ chunk('tail') }}
    SUB LR1 LR5 {{ cr.chunks }} ; INC LR3 1 ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.rows }} batch ;;
    HALT ;;
