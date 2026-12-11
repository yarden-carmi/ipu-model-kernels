{% macro mac(slot='LR0', first=false) -%}
    MULT.RC.VE {{ slot }} LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro rhs(slot='LR0') -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} {{ slot }} ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;
{%- endmacro %}
{% macro next_head(tag) %}
    INC LR5 1 ; INC LR6 1 ; ADD LR3 LR3 {{ cr.head_rows }} ;;
    ADD LR2 LR2 {{ cr.k }} ; SET LR11 CR0 ;
    BEQ LR5 {{ cr.b }} done ;;
    INC LR11 128 ;;
    BLT.S LR2 LR11 {{ tag }}_normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ;;
{{ tag }}_normalized:
    BLT.S LR6 {{ cr.out0_d1 }} {{ tag }} ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B {{ tag }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ;;
    INC LR10 2 ;;
    BNE {{ cr.tiles }} LR10 regular_head ;;
    DEC LR4 1 ; B paired_head ;;

{# The 32-aligned heads never straddle a query row. Reuse the query load
   across all column tiles, streaming RHS rows one MAC ahead. #}
regular_head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
regular_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR1 ;;
regular_tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.k }} ;;
    DEC LR9 1 ; DEC LR12 4 ; {{ rhs() }} ;;
    {{ mac(first=true) }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ;;
regular_reduce:
{% for i in range(2) %}
    {{ mac() }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 {% if loop.last %}; DEC LR12 2 ; BGT.S LR12 CR1 regular_reduce {% endif %};;
{% endfor %}
    {{ mac() }} INC LR15 1 ; BLT.S LR10 {{ cr.tiles }} regular_more ;;
    {{ store('H') }};
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.m }} regular_row ;;
    {{ next_head('regular_head') }}
regular_more:
    {{ store('L') }} INC LR4 1 ; INC LR10 1 ; B regular_tile ;;

{# For two column tiles, pin the first RHS row of each tile in its own
   cyclic slot. Overlap stores and the next query load with boundary MACs. #}
paired_head:
    SET LR11 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    INC LR11 128 ; INC LR10 128 ; SET LR7 LR1 ;;
    INC LR10 128 ;;
    SET LR9 LR3 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ rhs('LR11') }} ADD LR7 LR7 {{ cr.arows }} ;;
    {{ rhs('LR10') }} INC LR9 1 ; ADD LR12 LR2 {{ cr.k }} ;;
    DEC LR12 4 ; SET LR9 LR3 ;;

{% macro middle(tag, extra) %}
paired_loop_{{ tag }}:
    {{ mac() }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; BLT.S LR15 LR12 paired_loop_{{ tag }} ;;
    {{ mac() }} {{ rhs() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; {{ extra }} ;;
{% endmacro %}

paired_first:
    {{ mac('LR11', true) }} {{ rhs() }} INC LR9 2 ; SET LR15 LR2 ;;
    {{ middle('a', 'INC LR8 1') }}
    {{ mac() }} {{ store('L') }} SET LR9 LR3 ; INC LR15 1 ; INC LR4 1 ;;
    {{ mac('LR10', true) }} {{ rhs() }} INC LR9 3 ; SET LR15 LR2 ;;
    {{ middle('b', 'BEQ LR8 ' ~ cr.m ~ ' paired_last') }}
    {{ mac() }} LD.MULT R0 LR7 {{ cr.in0 }} ; {{ store('H') }} SET LR9 LR3 ; INC LR15 1 ; INC LR4 1 ;;
    {{ mac('LR11', true) }} {{ rhs() }} INC LR9 2 ; SET LR15 LR2 ; ADD LR7 LR7 {{ cr.arows }} ; B paired_loop_a ;;
paired_last:
    {{ mac() }} {{ store('H') }} INC LR15 1 ; INC LR4 1 ;;
    {{ next_head('paired_head') }}

done:
    HALT ;;
