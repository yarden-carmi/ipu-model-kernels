{# Outer product: put N rather than M on the vector lanes. The resident
   query row supplies the scalar and RHS vectors stream through RC. #}
{% set one_row = k <= 128 and 128 % k == 0 and in0_d2 % 128 == 0 %}
{% macro product(first) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_rhs() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.bpitch }} ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.b }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR5 1 ; SUB LR4 LR4 {{ cr.bpitch }} ;;
head:
    SET LR6 {{ cr.m }} ;;
row:
    SET LR8 CR0 ; {% if one_row %}LD.MULT R0 LR2 {{ cr.in0 }} ;{% endif %} ;;
tile:
    ADD LR9 LR4 LR8 ; SET LR10 LR3 ; {% if one_row and k > 2 %}ADD LR12 LR3 {{ cr.loop_end }} ;{% endif %} ;;
{% if one_row %}
    {{ next_rhs() }} DEC LR10 1 ;;
    {% if k > 1 %}
    {{ product(true) }} {{ next_rhs() }} INC LR10 1 ;;
    {% if k > 2 %}
reduce:
    {{ product(false) }} {{ next_rhs() }} INC LR10 1 ; BLT.S LR10 LR12 reduce ;;
    {% endif %}
    {{ product(false) }} INC LR10 1 ;;
    {% else %}
    {{ product(true) }} INC LR10 1 ;;
    {% endif %}
{% else %}
    SET LR11 {{ cr.k }} ; SET LR13 LR2 ; SET LR12 LR7 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ next_rhs() }} DEC LR10 1 ;;
    {{ product(true) }} DEC LR11 1 ; INC LR10 1 ;;
advance:
    INC LR10 1 ; INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} wrap_feature ;;
    BLT.S LR10 LR15 check_remaining ;;
    B next_a ;;
wrap_feature:
    SET LR12 CR0 ;;
next_a:
    INC LR13 1 ; SET LR10 CR0 ;;
    BEQ LR11 CR0 reduced ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
check_remaining:
    BEQ LR11 CR0 reduced ;;
    {{ next_rhs() }} ;;
    {{ product(false) }} DEC LR11 1 ; B advance ;;
{% endif %}
reduced:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    {{ store('H') }} DEC LR6 1 ;;
{% if one_row %}
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR15 row_advanced ;;
    SET LR3 CR0 ; INC LR2 1 ;;
row_advanced:
{% else %}
    SET LR2 LR13 ; SET LR3 LR10 ; SET LR7 LR12 ;;
{% endif %}
    BNE LR6 CR0 row ;;
    DEC LR1 1 ; SUB LR4 LR9 LR8 ;;
    INC LR4 1 ;;
    BNE LR1 CR0 head ;;
    B done ;;
full:
    {{ store('L') }} B tile ;;
done:
    HALT ;;
