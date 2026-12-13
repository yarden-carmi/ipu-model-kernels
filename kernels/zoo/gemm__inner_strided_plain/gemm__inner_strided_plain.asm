{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; DEC LR6 1 ; BNE LR6 CR1 more ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR9 {{ cr.n }} ; SET LR7 CR0 ;;
channel:
    SET LR2 LR8 ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR6 {{ cr.chunks }} ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
dot:
    {{ mac() }}
    INC LR7 1 ; DEC LR9 1 ; BEQ LR9 CR1 last ;;
    BNE LR7 {{ cr.last }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ; B channel ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
more:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; B dot ;;
