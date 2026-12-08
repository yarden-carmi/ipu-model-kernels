{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
tile:
    SET LR2 LR8 ; {{ step('CR1', first=true) }} ; SET LR9 {{ cr.k }} ;;
loop_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 1 ;;
    {{ step('LR3') }} ; ADD LR2 LR2 {{ cr.pitch }} ; BNE LR9 CR0 loop_k ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR10 1 ;;
    INC LR5 1 ;;
    INC LR11 1 ; INC LR3 1 ; INC LR12 1 ;;
    BEQ LR11 {{ cr.in0_d1 }} next_batch ;;
    BNE LR12 LR14 row ;;
    SET LR12 CR0 ; DEC LR3 128 ; INC LR8 1 ; B row ;;
next_batch:
    ADD LR13 LR13 {{ cr.batchstride }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR8 LR13 ; SET LR3 CR0 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
