{# A is packed by feature; B is packed by key token. A multiply
   broadcasts one A feature over a B row (operands share a QF). #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro step(first=false) %}
    {{ load_b() }} ;;
    {{ mac(first) }} DEC LR12 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro next_head(target) %}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
normalize_{{ target }}:
    BLT.S LR2 LR11 normalized_{{ target }} ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ;;
    B normalize_{{ target }} ;;
normalized_{{ target }}:
    BLT.S LR6 {{ cr.out0_d1 }} {{ target }} ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ;;
    B {{ target }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; BEQ {{ cr.k }} LR10 fast_head ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR15 LR2 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {{ step(true) }}
    B advance ;;
inner:
    {{ step() }}
advance:
    BEQ LR12 CR0 store_tile ; INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 inner ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    B inner ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.m }} row ;;
    {{ next_head('head') }}
full:
    {{ store('L') }}
    INC LR4 1 ;;
    B tile ;;

{# A 64-wide head never spans A rows. Keep the A load resident across
   full output tiles and pipeline the B load with the preceding MAC. #}
fast_head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
fast_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR1 ;;
fast_tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.k }} ;;
    DEC LR9 1 ; DEC LR12 2 ; {{ load_b() }} ;;
    {{ mac(true) }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ;;
fast_reduce:
    {{ mac() }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 1 ; BGT.S LR12 CR1 fast_reduce ;;
    {{ mac() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BLT.S LR10 {{ cr.tiles }} fast_more ;;
    {{ store('L') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.m }} fast_row ;;
    {{ next_head('fast_head') }}
fast_more:
    {{ store('L') }}
    INC LR4 1 ; INC LR10 1 ; B fast_tile ;;
done:
    HALT ;;
