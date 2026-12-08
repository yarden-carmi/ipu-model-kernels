{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR14 CR0 ;;
    INC LR14 127 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
tile:
    SET LR2 LR8 ; SET LR3 CR0 ; SET LR9 {{ cr.k }} ;;
    DEC LR3 1 ;;
    {{ step('CR1', true) }} ;;
loop_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for i in range(32) %}
{% for j in range(4) %}
    {{ step('LR3') }} ; INC LR3 1 ; DEC LR9 1 ; BEQ LR9 CR1 end_k ;;
{% endfor %}
{% endfor %}
    SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ; B loop_k ;;
end_k:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR10 1 ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.chunks }} ; BNE LR10 CR0 row ;;
    HALT ;;
