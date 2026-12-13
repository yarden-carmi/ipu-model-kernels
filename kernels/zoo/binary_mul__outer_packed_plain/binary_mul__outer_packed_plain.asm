{% set blocks = in0_d1 // 32 %}
{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{% set qr = cr.qf_c3 ~ '.L' %}
{% macro load(base, slot) %}LD.MULT.CYCLIC LR6 {{ base }} LR{{ slot }}{% endmacro %}
{% macro affine(reload, last) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; {% if reload %}{{ load(cr.c2, 1) }} ; {% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; {% if reload %}{{ load(cr.c1, 2) }} ; {% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; {% if reload %}{{ load(cr.c3, 3) }} ; {% endif %} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ ds }} {{ qr }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR4 1 ; INC LR7 1 {% if reload %}; {{ load(cr.c0, 0) }} ; {{ 'SET LR6 CR0' if last else 'INC LR6 1' }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    INC LR1 128 ; INC LR2 128 ; INC LR3 128 ;;
    INC LR2 128 ; INC LR3 128 ;;
    INC LR3 128 ;;
    {{ load(cr.c0, 0) }} ;;
{% if blocks == 1 %}
    {{ load(cr.c2, 1) }} ;;
    {{ load(cr.c1, 2) }} ;;
    {{ load(cr.c3, 3) }} ;;
{% endif %}
group:
{% for block in range(blocks) %}
    {{ affine(blocks != 1, loop.last) }}
{% endfor %}
    INC LR5 1 ; SET LR6 CR0 ; BLT.S LR5 {{ cr.last_group }} group ;;
    HALT ;;
