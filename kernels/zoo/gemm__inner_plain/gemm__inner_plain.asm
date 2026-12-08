{# Broadcast lane zero from each input row across output channels. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; DEC LR5 1 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; ADD LR7 LR8 LR14 ; {{ load('LR0') }} ;;
    DEC LR2 1 ; DEC LR7 2 ;;
    {{ mac('CR1', true) }} ; {{ load('LR0') }} ; BEQ LR14 CR1 scalar_last ;;
scalar:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ mac('LR3') }} ; {{ load('LR0') }} ; BLT.S LR2 LR7 scalar ;;
scalar_last:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ mac('LR3') }} ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; SET LR8 LR2 ; DEC LR10 1 ;;
    INC LR8 1 ; BNE LR10 CR0 row ;;
    HALT ;;
