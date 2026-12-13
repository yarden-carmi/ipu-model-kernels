{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac() %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR6 1 ; DEC LR7 1 ; BLT.S LR6 LR12 lane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.minusone }} ; SET LR10 {{ cr.m }} ;;
row:
    SET LR4 CR0 ; SET LR9 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR5 LR1 ; SET LR6 LR2 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR7 {{ cr.k }} ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR6 1 ;;
    ADD LR12 LR6 LR7 ;;
    DEC LR12 1 ;;
    BLT.S LR12 {{ cr.last_lane }} lane ;;
    SET LR12 {{ cr.last_lane }} ;;
lane:
    {{ mac() }}
    BEQ LR12 {{ cr.last_lane }} next_chunk ;;
    INC LR6 1 ; B finish_tile ;;
next_chunk:
    INC LR5 1 ; SET LR6 CR0 ; BNE LR7 CR0 chunk ;;
finish_tile:
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR1 LR5 ; SET LR2 LR6 ;;
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
