{# Outer product as in the seed: broadcast one key feature over a query
   tile. The two packed key features have separate scalar lanes, but the
   same pair stride. Walk those addresses directly, without staging. #}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0
{%- endmacro %}
{% macro mac(first, odd) -%}
    MULT.RC.VE LR0 {{ 'LR14' if odd else 'LR12' }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro product(tag, first, odd, next) %}
{{ tag }}:
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    {% if odd %} SUB LR10 LR10 LR7 ;; ADD LR10 LR10 {{ cr.pairrows }}
    {% else %} ADD LR10 LR10 LR7 {% endif %} ;;
    {{ load_b() }} ;;
    ADD LR9 LR9 {{ cr.tiles }} ; DEC LR11 1 ;;
    {{ mac(first, odd) }} ; BNE LR11 CR0 {{ next }} ;;
    B {{ tag.split('_')[0] }}_store ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; B even_head ;;

{% macro head(tag, odd) %}
{{ tag }}_head:
    SET LR12 CR0 ; SET LR15 CR0 ;;
{{ tag }}_column:
    SET LR14 LR12 ; SET LR7 {{ cr.oddrow }} ; SET LR8 CR0 ;;
    INC.MODP2 LR14 LR13 7 ;;
    BGE.S LR14 LR12 {{ tag }}_tile ;;
    INC LR7 1 ;;
{{ tag }}_tile:
    ADD LR9 LR3 LR8 ; ADD LR10 LR4 LR15 ; SET LR11 {{ cr.k }} ;;
    {% if odd %} ADD LR10 LR10 LR7 ;; {% endif %}
    {{ product(tag ~ '_first', true, odd, tag ~ ('_even' if odd else '_odd')) }}
    {{ product(tag ~ '_even', false, false, tag ~ '_odd') }}
    {{ product(tag ~ '_odd', false, true, tag ~ '_even') }}
{{ tag }}_store:
    INC LR8 1 ;;
    BEQ LR8 {{ cr.tiles }} {{ tag }}_tail ;;
    {{ store('L') }}
    B {{ tag }}_tile ;;
{{ tag }}_tail:
    {{ store('H') }}
    BEQ LR5 {{ cr.endout }} done ;;
    BNE LR12 {{ cr.lastcol }}.L {{ tag }}_nextcol ;;
    BEQ LR15 {{ cr.lastcol }}.H {{ tag }}_nexthead ;;
{{ tag }}_nextcol:
    INC.MODP2 LR12 CR1 7 ;;
    BNE LR12 CR0 {{ tag }}_column ;;
    INC LR15 1 ; B {{ tag }}_column ;;
{{ tag }}_nexthead:
    SUB LR3 LR9 LR8 ; SUB LR4 LR10 LR15 ; SET LR11 {{ cr.k }} ;;
    INC LR3 1 ; INC LR6 1 ; INC.MODP2 LR11 CR0 1 ;;
    {% if odd %}
    BNE LR11 CR0 {{ tag }}_normalize ;;
    {% else %}
    BEQ LR11 CR0 {{ tag }}_normalize ;;
    {% endif %}
    SUB LR4 LR4 LR7 ;;
{{ tag }}_normalize:
    BEQ LR6 {{ cr.out0_d1 }} next_group ;;
    BEQ LR11 CR0 {{ tag }}_head ;;
    B {{ 'even' if odd else 'odd' }}_head ;;
{% endmacro %}
    {{ head('even', false) }}
    {{ head('odd', true) }}
next_group:
    ADD LR3 LR3 LR1 ; ADD LR4 LR4 LR2 ; SET LR6 CR0 ; B even_head ;;
done:
    HALT ;;
