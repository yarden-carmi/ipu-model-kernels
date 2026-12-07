{% set chunks = (in0_d1 + 127) // 128 %}
{% macro product(ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% if chunks == 1 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR1 1 ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
loop:
    {{ product(cr.tail) }} ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
{% endif %}
    {{ product(cr.tail) }} ; INC LR1 1 ; HALT ;;
{% else %}
    SET LR3 CR0 ; DEC LR1 1 ;;
outer:
{% for i in range(chunks) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ product(cr.tail if i == chunks - 1 else cr.full) }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
{% endfor %}
    SET LR3 CR0 ; BLT.S LR2 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
