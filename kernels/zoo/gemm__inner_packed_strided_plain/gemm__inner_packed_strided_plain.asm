{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR9 lane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ;;
    INC LR9 125 ; DEC LR7 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 {{ cr.chunks }} ;;
    DEC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR6 1 ;;
    DEC LR3 1 ;;
lane:
    {{ mac() }}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; DEC LR2 1 ; BNE LR2 CR1 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    ADD LR5 LR6 CR1 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
