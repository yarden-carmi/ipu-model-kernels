{% macro square(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
chunk:
    {{ square(cr.full ~ '.L') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
last:
    {{ square(cr.tail ~ '.L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} row ;;
    HALT ;;
