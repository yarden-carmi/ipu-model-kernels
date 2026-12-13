{# Reduce aligned cyclic K chunks directly into the output query lane. #}
{% macro dot(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR4 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{# Reuse each RHS chunk over the entire output row. The hot loop
   consumes one query and prefetches the next, stopping before padding. #}
{% macro sweep(tag, count, single, half, first, last=false) %}
    SET LR4 CR0 ; SET LR13 {{ count }} ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    SET LR5 LR6 ; DEC LR4 1 ; DEC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if not single %}
{{ tag }}:
    {{ dot(half, first) }} INC LR4 1 ; ADD LR5 LR5 {{ cr.asteps }}.L ; DEC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BNE LR13 CR1 {{ tag }} ;;
{% endif %}
    {{ dot(half, first) }} INC LR4 1{% if not last %} ; INC LR6 1 ; INC LR7 1{% endif %} ;;
{% endmacro %}
{% macro tile(tag, count, store_half, single=false) %}
{{ tag }}:
    SET LR6 LR1 ; SET LR7 LR2 ; SET LR9 {{ cr.chunks }} ;;
{% if k > 128 %}
    {{ sweep(tag ~ '_first', count, single, 'L', true) }}
    DEC LR9 1 ;;
    BEQ LR9 CR1 {{ tag }}_last ;;
{{ tag }}_middle:
    {{ sweep(tag ~ '_add', count, single, 'L', false) }}
    DEC LR9 1 ; BGT.S LR9 LR14 {{ tag }}_middle ;;
{{ tag }}_last:
{% endif %}
    {{ sweep(tag ~ '_tail', count, single, 'H', k <= 128, true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_ds }}.{{ store_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR12 {{ cr.b }} ; SET LR14 CR1 ;;
    INC LR14 1 ; DEC LR3 1 ; SET LR15 {{ cr.asteps }}.L ;;
{% if m > 128 %}
{% for bit in range(7) %}
    ADD LR15 LR15 LR15 ;;
{% endfor %}
{% endif %}
head:
    SET LR11 {{ cr.bsteps }}.H ;;
column:
    SET LR1 LR8 ; SET LR10 {{ cr.mtiles }}.L ;;
{% if m > 128 %}
    {{ tile('full', cr.asteps ~ '.H', 'L') }}
    ADD LR1 LR1 LR15 ; DEC LR10 1 ; BGT.S LR10 LR14 full ;;
{% endif %}
    {{ tile('tail', cr.mtiles ~ '.H', 'H', m % 128 == 1) }}
    ADD LR2 LR2 {{ cr.bsteps }}.L ; DEC LR11 1 ; BNE LR11 CR1 column ;;
    ADD LR8 LR8 {{ cr.ahead_step }} ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    HALT ;;
