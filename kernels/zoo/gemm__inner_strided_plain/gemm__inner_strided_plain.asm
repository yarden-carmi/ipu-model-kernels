{# Walk each packed output row; a dot product writes one output lane. #}
{% set chunks = (k + in0_d3 - 1) // in0_d3 %}
{% set blocked = m == out0_d1 and m % 128 == 0 and chunks <= 32 %}
{% macro shared_chunk(c) %}
    LD.MULT R0 LR11 {{ cr.w }}{% if c %} ; INC LR11 1{% endif %} ; SET LR10 LR7 ; SET LR9 LR12 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0{% if c %} ; INC LR10 {{ c }}{% endif %} ;;
{% for j in range(8) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if j %} ; INC LR9 1{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 {{ chunks }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
tile:
    LD.MULT R0 LR2 {{ cr.b }} ; SET LR9 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if blocked %}
    SET LR12 CR0 ;;
block:
    SET LR11 LR5 ;;
{% for c in range(chunks) %}
    {{ shared_chunk(c) }}
{% endfor %}
    INC LR7 {{ 8 * chunks }} ; INC LR8 8 ; INC LR12 8 ;;
    BLT.S LR12 {{ cr.rowend }} block ;;
    BNE LR8 {{ cr.m }} store ;;
    SET LR8 CR0 ; SET LR7 LR1 ; ADD LR5 LR5 {{ cr.chunks }} ;;
{% else %}
lane:
    SET LR10 LR7 ; SET LR11 LR5 ; SET LR12 CR0 ;;
{% if (k + in0_d3 - 1) // in0_d3 <= 32 %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.w }} ;;
{% for i in range((k + in0_d3 - 1) // in0_d3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
{% endif %}
{% endfor %}
{% else %}
dot:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; INC LR10 1 ; INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.chunks }} dot ;;
{% endif %}
    INC LR7 {{ (k + in0_d3 - 1) // in0_d3 }} ; INC LR8 1 ; INC LR9 1 ;;
    BNE LR8 {{ cr.m }} more ;;
    SET LR8 CR0 ; SET LR7 LR1 ; ADD LR5 LR5 {{ cr.chunks }} ;;
more:
    BEQ LR9 {{ cr.rowend }} store ;;
    BNE LR6 {{ cr.lasttile }} lane ;;
    BLT.S LR9 {{ cr.tailcount }} lane ;;
{% endif %}
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} tile ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    ADD LR1 LR1 LR14 ; INC LR3 1 ;;
    BLT.S LR3 LR15 batch ;;
    HALT ;;
