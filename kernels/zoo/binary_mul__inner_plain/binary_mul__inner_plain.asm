{% if (out0_d3 + 127) // 128 <= 32 %}
{% macro piped(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
group:
{% for c in range((out0_d3 + 127) // 128) %}
    {{ piped((cr.tail if c == (out0_d3 - 1) // 128 else cr.full) ~ '.L') }}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
{% else %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR0 tail ;;
chunk:
    {{ row(cr.full ~ '.L') }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.tail ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
{% endif %}
