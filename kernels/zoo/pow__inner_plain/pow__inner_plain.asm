{% macro square_row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if in0_d1 % 128 == 0 %}
row:
    {{ square_row(cr.full) }}
    BLT.S LR1 {{ cr.rows }} row ;;
{% else %}
item:
    {% if in0_d1 >= 128 %}
    SET LR3 CR0 ;;
chunk:
    {{ square_row(cr.full) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.full_chunks }} chunk ;;
    {% endif %}
    {{ square_row(cr.tail) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} item ;;
{% endif %}
    HALT ;;
