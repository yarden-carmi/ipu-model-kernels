{% macro step(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR9 {{ cr.m }} ;;
row:
    SET LR8 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
tile:
    SET LR5 {{ cr.chunks }} ; SET LR2 LR6 ;;
    DEC LR2 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
{% for i in range(31) %}
    {{ step(4*i) }}{{ step(4*i+1) }}{{ step(4*i+2) }}{{ step(4*i+3) }}
{% endfor %}
    {{ step(124) }}{{ step(125) }}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; DEC LR5 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; BNE LR5 CR0 chunk ;;
    DEC LR8 1 ;;
    BEQ LR8 CR0 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    ADD LR6 LR6 {{ cr.chunks }} ; DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    HALT ;;
