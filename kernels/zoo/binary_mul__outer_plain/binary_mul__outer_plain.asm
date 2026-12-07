{# Each pass streams one channel block, reusing its broadcast vector in R0. #}
{% macro product(ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{% endmacro %}
{% macro pass(label, ds) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR1 LR2 ; SET LR3 CR0 ; SUB LR4 LR2 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ {{ cr.lastrow }} CR0 {{ label }}_last ;;
{{ label }}_loop:
    {{ product(ds) }} ; ADD LR1 LR1 {{ cr.blocks }} ; ADD LR4 LR4 {{ cr.blocks }} ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.penultimate }} {{ label }}_loop ;;
{{ label }}_last:
    {{ product(ds) }} ; ADD LR4 LR4 {{ cr.blocks }} ; INC LR2 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; BEQ {{ cr.lastblock }} CR0 tail ;;
full:
    {{ pass('full', cr.active) }}
    BLT.S LR2 {{ cr.lastblock }} full ;;
tail:
    {{ pass('tail', cr.tail) }}
    HALT ;;
