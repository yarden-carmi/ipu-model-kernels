{% macro tap() %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
row:
    SET LR3 CR0 ; SET LR8 {{ cr.tiles }} ;;
tile:
    SET LR4 LR3 ; SET LR5 LR1 ; SET LR7 {{ cr.chunks }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 CR0 ;;
    DEC LR6 1 ; INC LR5 1 ;;
{% for i in range(2) %}{% for j in range(32) %}{{ tap() }}{% endfor %}{% endfor %}
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR3 LR4 ; DEC LR8 1 ; BNE LR8 CR1 tile ;;
    SET LR1 LR5 ; INC LR9 1 ; BLT.S LR9 {{ cr.lastrow }} row ;;
    HALT ;;
