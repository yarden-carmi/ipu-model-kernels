{% macro product(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
group:
    SET LR2 CR1 ;;
{% if out0_d1 > 128 %}
chunk:
    {{ product(cr.full) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.chunks }} chunk ;;
{% endif %}
    {{ product(cr.tail) }}
    BLT.S LR1 {{ cr.rows }} group ;;
    HALT ;;
