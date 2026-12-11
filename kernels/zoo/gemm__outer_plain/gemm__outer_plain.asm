{% set f = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ iq }} ; ACC.ADD {{ extra }} ;;
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.s0_m }} ;;
    DEC LR5 1 ; DEC LR8 1 ;;
pixel:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ iq }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{ cr.slot_last }} ; BNE LR9 CR0 prepare ;;
    SET LR7 {{ cr.last_lane }} ;;
prepare:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BEQ LR7 CR0 drain ;;
    DEC LR7 2 ; DEC LR3 1 ;;
lane:
    {{ mac('; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR7 lane') }}
    INC LR3 1 ;;
drain:
    {{ mac('; BNE LR9 CR0 chunk') }}
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; DEC LR6 1 ;;
    DEC LR5 1 ; BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 pixel ;;
    HALT ;;
