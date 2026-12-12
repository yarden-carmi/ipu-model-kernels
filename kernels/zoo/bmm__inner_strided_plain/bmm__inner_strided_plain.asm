{# Broadcast the current query feature over one row of key tokens. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR13 1 ; ADD LR9 LR9 {{ cr.rhs_step }} ;
{%- endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR6 {{ cr.b }} ; SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR8 {{ cr.m }} ;;
query:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR1 ; SET LR12 {{ cr.k }} ;;
    SET LR13 LR2 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR13 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} DEC LR12 1 ;;
chunk:
    BEQ LR12 CR0 store_tile ;;
    INC LR13 1 ;;
    SUB LR14 LR15 LR13 ;;
    BNE LR13 LR15 span ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR13 CR0 ; SET LR14 LR15 ;;
span:
    BLT.S LR14 LR12 bounded ;;
    SET LR14 LR12 ;;
bounded:
    SUB LR12 LR12 LR14 ; DEC LR13 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; BEQ LR14 CR1 last ;;
    DEC LR14 1 ;;
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR14 1 ; BNE LR14 CR1 reduce ;;
last:
    {{ mac() }} B chunk ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ store('H') }}
    DEC LR8 1 ; ADD LR2 LR2 {{ cr.query_step }}.L ; ADD LR1 LR1 {{ cr.query_step }}.H ;;
    BLT.S LR2 LR15 next_query ;;
    SUB LR2 LR2 LR15 ; INC LR1 1 ;;
next_query:
    BNE LR8 CR0 query ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    ADD LR3 LR3 {{ cr.head_rows }} ; B head ;;
full:
    {{ store('L') }}
    B tile ;;
done:
    HALT ;;
