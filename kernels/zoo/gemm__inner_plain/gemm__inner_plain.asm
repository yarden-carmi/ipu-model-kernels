{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% endmacro %}
{% macro chunk(name, count, limit, more=false) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 LR14 ;;
{% if count > 1 %}
{{ name }}_lane:
    {{ mac() }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 {{ limit }} {{ name }}_lane ;;
{% endif %}
{% if more %}
    {{ mac() }} ; INC LR3 1 ; {{ weight() }} ; DEC LR9 1 ; BLT.S CR1 LR9 full_chunk ;;
{% else %}
    {{ mac() }} ; INC LR3 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR6 1 ;;
{% endif %}
{% endmacro %}
{% macro add(qf, next_base='') %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qf }}.L ; ACC.ADD{% if next_base %} ; LD.MULT R0 LR5 {{ next_base }}{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 LR14 ;;
    SET LR10 {{ cr.s0_m }} ;;
row:
    SET LR4 LR14 ; SET LR6 {{ cr.tiles }} ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR9 1 ; {{ weight() }} ;;
{% if s0_k > 128 %}
full_chunk:
    {{ chunk('full', 128, 'LR13', true) }}
{% endif %}
    {{ chunk('final', (s0_k - 1) % 128 + 1, 'LR12') }}
    {{ add(cr.qf_in1, cr.addend) }} ;;
    {{ add(cr.qf_addend) }} ; BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
