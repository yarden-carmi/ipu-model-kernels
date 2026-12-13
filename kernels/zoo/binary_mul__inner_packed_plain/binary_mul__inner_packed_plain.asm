{% set plane = (in0_d2 * in0_d3 + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro row(ds, next=true, branch='', count=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if next %}; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ cr.qf_c1 }}.L ; ACC.ADD {% if count %}; INC LR7 1{% endif %} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    ADD LR2 LR1 LR1 ; DEC LR5 1 ;;
    ADD LR3 LR2 LR1 ;;
batch:
    SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if plane > 8 %}
group:
    {% for j in range(8) %}
        {{ row(full, true, 'BLT.S LR7 ' ~ cr.groups ~ ' group' if loop.last else '', loop.first) }}
    {% endfor %}
{% endif %}
{% for j in range((plane - 1) % 8) %}
    {{ row(full) }}
{% endfor %}
    {{ row(cr.tail ~ '.L', false) }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} channel ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d0 }} batch ;;
    HALT ;;
