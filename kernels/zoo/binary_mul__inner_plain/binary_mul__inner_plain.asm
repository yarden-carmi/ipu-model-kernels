{% macro product(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
{% if out0_d2 > 128 %}
{% if (out0_d2 - 1) // 128 <= 32 %}
{% for i in range((out0_d2 - 1) // 128) %}
    {{ product(cr.full ~ '.L') }}
{% endfor %}
{% else %}
chunk:
    {{ product(cr.full ~ '.L') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% endif %}
    {{ product(cr.tail ~ '.L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
