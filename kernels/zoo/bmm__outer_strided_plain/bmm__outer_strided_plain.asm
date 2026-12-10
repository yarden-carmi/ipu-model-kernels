    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR8 CR0 ;;
{# Each product broadcasts one query scalar over a full key-token row.
   Refill the query register after the multiply, then refill the cyclic
   key slot in the second word. The last product never issues a refill. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_a() -%}
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.agap }} ;
{%- endmacro %}
{% macro next_b() -%}
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.arows }} ;
{%- endmacro %}
tile:
    ADD LR9 LR1 LR6 ; ADD LR10 LR2 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
    {{ next_b() }} BEQ LR11 CR0 single ;;
    {{ mac(true) }} {{ next_a() }} ;;
    {{ next_b() }} DEC LR11 1 ; BEQ LR11 CR1 last ;;
reduce:
    {{ mac(false) }} {{ next_a() }} ;;
    {{ next_b() }} DEC LR11 1 ; BGT.S LR11 CR1 reduce ;;
last:
    {{ mac(false) }} INC LR8 1 ; B store ;;
single:
    {{ mac(true) }} INC LR8 1 ;;
store:
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.m }} next_head ;;
    BLT.S LR7 LR13 row ;;
    SET LR7 CR0 ; INC LR6 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    B next_head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
next_head:
    SET LR3 CR0 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR15 ; B head ;;
done:
    HALT ;;
