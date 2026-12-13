{% set qi = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro affine(ds, step='', finish='') %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.in0 }} {{ step }} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR11 1 {{ finish }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ; DEC LR11 1 ; DEC LR9 1 ;;
plane:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
column:
{% if blocks > 33 %}
full_block:
    {{ affine(cr.full ~ '.L', ' ; INC LR12 1', ' ; BLT.S LR12 LR9 full_block') }}
    SET LR12 CR0 ;;
{% else %}
{% for i in range(blocks - 1) %}
    {{ affine(cr.full ~ '.L') }}
{% endfor %}
{% endif %}
    {{ affine(cr.tail ~ '.L', ' ; INC LR13 1', ' ; BLT.S LR13 LR8 column') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;
