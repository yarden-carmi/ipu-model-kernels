{% macro chunk(i, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == chunks - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro row(last) %}
    SET LR2 CR0 ;;
{% for i in range(chunks) %}
    {{ chunk(i, not last or i != chunks - 1) }}
{% endfor %}
{% endmacro %}
    SET LR4 {{ cr.start }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rows > 1 %}
loop:
    {{ row(false) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.bound }} loop ;;
{% endif %}
    {{ row(true) }}
    HALT ;;
