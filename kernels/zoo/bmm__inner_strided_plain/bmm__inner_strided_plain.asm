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
    SET LR6 CR0 ; BEQ {{ cr.k }} LR10 fast_start ;;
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

{# Tile-major traversal pins the first two keys and overlaps the next
   query load with the final multiply and store. #}
{% macro fast_mac(slot, first=false) -%}
    MULT.RC.VE {{ slot }} {{ 'LR2' if first else 'LR15' }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
fast_start:
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR6 {{ cr.k }} ;;
    INC LR11 128 ; INC LR13 128 ; DEC LR6 4 ;;
    INC LR13 128 ; SET LR3 {{ cr.tiles }} ;;
fast_head:
    SET LR10 CR0 ; INC LR5 1 ;;
fast_tile:
    ADD LR9 LR3 LR10 ; SET LR7 LR1 ; SET LR8 {{ cr.m }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR11 ; SUB LR9 LR9 {{ cr.tiles }} ; ADD LR14 LR4 LR10 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; ADD LR9 LR9 {{ cr.tiles }} ; SUB LR14 LR14 {{ cr.tiles }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
fast_row:
    {{ fast_mac('LR11', true) }} SET LR15 LR2 ; ADD LR9 LR3 LR10 ; SET LR12 LR6 ;;
    {{ fast_mac('LR13') }} {{ load_b() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
fast_reduce:
    {{ fast_mac('LR0') }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 1 ; BGT.S LR12 CR1 fast_reduce ;;
    {{ fast_mac('LR0') }} {{ load_b() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR8 1 ; BEQ LR8 CR1 fast_last ;;
{% macro fast_store() -%}
    {{ fast_mac('LR0') }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;
{%- endmacro %}
    {{ fast_store() }} LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.arows }} ; ADD LR14 LR14 {{ cr.tiles }} ; INC LR15 1 ; B fast_row ;;
fast_last:
    {{ fast_store() }} ADD LR14 LR14 {{ cr.tiles }} ; INC LR10 1 ; INC LR15 1 ;;
    BLT.S LR10 {{ cr.tiles }} fast_tile ;;
    ADD LR3 LR3 {{ cr.key_step }} ; ADD LR2 LR2 {{ cr.k }} ; BEQ LR5 {{ cr.b }} done ;;
    ADD LR4 LR14 CR1 ; BLT.S LR2 LR11 fast_head ;;
    DEC LR2 128 ; INC LR1 1 ; B fast_head ;;
done:
    HALT ;;
