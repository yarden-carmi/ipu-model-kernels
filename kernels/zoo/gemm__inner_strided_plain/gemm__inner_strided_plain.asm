{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; DEC LR6 1 ; BNE LR6 CR1 more ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR7 CR0 ; SET LR9 {{ cr.n }} ;;
channel:
    SET LR10 {{ cr.rows }} ; SET LR2 {{ cr.minusone }} ;;
row:
    SET LR4 LR8 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR6 {{ cr.chunks }} ;;
{% if in0_d1 * ((in0_d3 + 127) // 128) <= 32 %}
{% for i in range(in0_d1 * ((in0_d3 + 127) // 128)) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 {% if loop.last %}; DEC LR10 1{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
dot:
    {{ mac() }}
{% endif %}
    INC LR7 1 ; DEC LR2 1 ; BNE LR7 {{ cr.last }} no_flush ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ;;
no_flush:
    {% if in0_d1 * ((in0_d3 + 127) // 128) > 32 %}DEC LR10 1 ; BNE LR10 CR1 row{% else %}BNE LR10 CR0 row{% endif %} ;;
    SET LR8 LR4 ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    BEQ LR7 CR0 finish ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
finish:
    HALT ;;
{% if in0_d1 * ((in0_d3 + 127) // 128) > 32 %}
more:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; B dot ;;
{% endif %}
