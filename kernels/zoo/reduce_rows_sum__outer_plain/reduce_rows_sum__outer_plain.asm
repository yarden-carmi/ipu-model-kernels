{% macro block(ds, label) %}
    SET LR2 LR1 ; SET LR3 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR3 {{ cr.n }} {{ label }}_single ;;
    ADD LR2 LR2 {{ cr.blocks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR3 1 ; ADD LR2 LR2 {{ cr.blocks }} ;;
    BEQ LR3 {{ cr.n }} {{ label }}_last ;;
{{ label }}_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.blocks }} ; BLT.S LR3 {{ cr.n }} {{ label }}_loop ;;
{{ label }}_last:
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ CR0 CR0 {{ label }}_store ;;
{{ label }}_single:
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{{ label }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    BEQ LR1 {{ cr.last }} last ;;
full:
    {{ block(cr.full, 'full_block') }}
    BLT.S LR1 {{ cr.last }} full ;;
last:
    {{ block(cr.tail, 'last_block') }}
    HALT ;;
