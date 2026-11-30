{% macro copy(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
row:
    SET LR2 CR0 ;;
    BEQ {{ cr.before_tail }} CR0 partial ;;
chunk:
    {{ copy(cr.full) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.before_tail }} chunk ;;
partial:
    {{ copy(cr.tail) }}
    BLT.S LR1 {{ cr.total }} row ;;
    HALT ;;
