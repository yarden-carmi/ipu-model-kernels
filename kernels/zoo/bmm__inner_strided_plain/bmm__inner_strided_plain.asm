{# RHS lanes are output columns; each streamed feature updates a full tile. #}
{% set full = cr.widths ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro rhs() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro start(first=false) %}
    {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; SET LR15 LR2 ; SET LR12 {{ cr.s0_k }} ;;
    {{ mac(first) }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR6 {{ cr.group }}.H ;;
    INC LR14 128 ; DEC LR4 1 ; SUB LR3 LR3 {{ cr.tiles }} ;;
head:
    ADD LR7 LR1 LR13 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ start(true) }}
reduce:
    {% for half in range(2) %}
    {% for i in range(31) %}
    {{ mac() }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 {% if half == 1 and loop.last %}; DEC LR12 64 {% endif %};;
    {% endfor %}
    {% endfor %}
    {{ mac() }} INC.MODP2 LR15 CR1 7 ; BEQ LR12 CR0 scaled ;;
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 same_a ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
same_a:
    {# Chunks after a 64-aligned head's first chunk alternate halves. #}
    {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ;;
    {{ mac() }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; B reduce ;;
scaled:
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.dot }} LR0 ; INC LR10 1 ;;
    LD.MULT R0 LR0 {{ cr.dot }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; BEQ LR10 {{ cr.tiles }} tail ;;
    {{ store('L') }}
    B tile ;;
tail:
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.group }}.L row ;;
    DEC LR5 1 ; ADD LR3 LR3 {{ cr.rhs_head }} ;;
    BEQ LR5 CR0 done ;;
    ADD LR2 LR2 {{ cr.s0_k }} ; DEC LR6 1 ;;
    BEQ LR6 CR0 next_group ;;
norm:
    BLT.S LR2 LR14 head ;;
    SUB LR2 LR2 LR14 ; INC LR13 1 ; B norm ;;
next_group:
    SUB LR1 LR7 LR13 ;;
    SET LR13 CR0 ; SET LR2 CR0 ; SET LR6 {{ cr.group }}.H ; B head ;;
done:
    HALT ;;
