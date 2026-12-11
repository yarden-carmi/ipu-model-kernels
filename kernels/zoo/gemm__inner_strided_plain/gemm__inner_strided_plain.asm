{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR15 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% if k % in0_d3 == 0 %}
segment:
    SET LR1 {{ cr.in0_d3 }} ;;
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 ;;
    INC LR3 1 ; BNE LR1 CR0 dot ;;
    SUB LR10 LR10 {{ cr.in0_d3 }} ; INC LR11 1 ; SET LR3 CR0 ;;
    BEQ LR10 CR0 finished_dot ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; B segment ;;
finished_dot:
{% else %}
dot:
    {{ planes('LR3') }}
    DEC LR10 1 ; INC LR3 1 ;;
    BNE LR3 {{ cr.in0_d3 }} same_row ;;
    SET LR3 CR0 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
same_row:
    BNE LR10 CR0 dot ;;
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR3 ; SET LR6 LR11 ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
