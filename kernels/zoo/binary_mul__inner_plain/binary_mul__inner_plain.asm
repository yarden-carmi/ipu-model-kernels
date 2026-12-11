{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
group:
{% if (in0_d3 + 127) // 128 <= 32 %}
{% for i in range((in0_d3 + 127) // 128 - 1) %}
    {{ row(cr.full ~ '.L') }}
{% endfor %}
{% else %}
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.full ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
