{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    SET LR14 {{ cr.in0_d1 }} ;;
    INC LR15 127 ; SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.k }} ;;
    {{ step('CR1', true) }} ;;
loop_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ step('LR11') }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR9 1 ; BNE LR9 CR1 loop_k ;;
end_k:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR10 1 ;;
    INC LR5 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    INC LR11 1 ; BEQ LR11 LR15 next_block ;;
    BNE LR10 CR0 row ;;
    HALT ;;
next_block:
    SET LR11 CR0 ; INC LR8 1 ; BNE LR10 CR0 row ;;
    HALT ;;
next_batch:
    SET LR11 CR0 ; ADD LR13 LR13 {{ cr.batchstride }} ; SET LR14 {{ cr.in0_d1 }} ;;
    SET LR8 LR13 ; BNE LR10 CR0 row ;;
    HALT ;;
