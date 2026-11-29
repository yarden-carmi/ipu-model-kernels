{% macro mac() %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR3 LR3 {{ cr.batches }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.batches }} ;;
batch:
    SET LR8 CR0 ; SET LR11 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR3 LR9 ; INC LR2 1 ;;
    SUB LR3 LR3 {{ cr.batches }} ;;
{% for i in range(8) %}    {{ mac() }}
{% endfor %}
    DEC LR7 1 ;;
    BNE LR7 CR0 chunk ;;
    BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ; INC LR4 1 ;;
    B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR8 LR2 ; DEC LR11 1 ;;
    BNE LR11 CR0 row ;;
    INC LR9 1 ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
