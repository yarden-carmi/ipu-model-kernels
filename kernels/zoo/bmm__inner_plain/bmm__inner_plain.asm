{# Reduce aligned K chunks into channel lanes of one query row. #}
{% macro dot(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR4 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{% macro sweep(tag, width, single, half, first, last=false) %}
    SET LR4 CR0 ; SET LR5 LR7 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR15 {{ width }} ;;
    DEC LR4 1 ; {% if width == 'CR0' %}INC LR15 127{% else %}DEC LR15 1{% endif %} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% if not single %}
{{ tag }}:
    {{ dot(half, first) }} INC LR4 1 ; ADD LR5 LR5 {{ cr.bsteps }}.L ; DEC LR15 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BNE LR15 CR1 {{ tag }} ;;
{% endif %}
    {{ dot(half, first) }} INC LR4 1{% if not last %} ; INC LR6 1 ; INC LR7 1{% endif %} ;;
{% endmacro %}
{% macro tile(tag, width, store_half, single=false) %}
{{ tag }}:
    SET LR6 LR1 ; SET LR7 LR13 ; SET LR8 {{ cr.loop_sizes }}.L ;;
{% if k > 128 %}
    {{ sweep(tag ~ '_first', width, single, 'L', true) }}
    DEC LR8 1 ;;
    BEQ LR8 CR1 {{ tag }}_last ;;
{{ tag }}_middle:
    {{ sweep(tag ~ '_add', width, single, 'L', false) }}
    DEC LR8 1 ;;
    BNE LR8 CR1 {{ tag }}_middle ;;
{{ tag }}_last:
{% endif %}
    {{ sweep(tag ~ '_tail', width, single, 'H', k <= 128, true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_ds }}.{{ store_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% endmacro %}
group:
    SET LR11 LR12 ;;
head:
    SET LR10 LR3 ; SET LR9 {{ cr.loop_sizes }}.H ;;
    ADD LR9 LR9 LR9 ;;
{% if m % 2 %}    INC LR9 1 ;;
{% endif %}
query:
    SET LR14 LR10 ; SET LR13 LR2 ;;
{% if n > 128 %}
    {{ tile('full', 'CR0', 'L') }}
    ADD LR13 LR5 {{ cr.bsteps }}.L ; INC LR14 1 ; ADD LR15 LR10 {{ cr.asteps }}.H ;;
    SUB LR13 LR13 {{ cr.loop_sizes }}.L ; DEC LR15 1 ;;
    INC LR13 1 ; BNE LR14 LR15 full ;;
{% endif %}
    {{ tile('tail', cr.bsteps ~ '.H', 'H', n % 128 == 1) }}
    ADD LR1 LR1 {{ cr.asteps }}.L ; DEC LR9 1 ; BEQ LR9 CR1 next_head ;;
    ADD LR10 LR10 {{ cr.out_stride }} ; B query ;;
next_head:
    ADD LR2 LR2 {{ cr.head_stride }} ; ADD LR3 LR3 {{ cr.asteps }}.H ; DEC LR11 1 ; BNE LR11 CR1 head ;;
    ADD LR3 LR10 {{ cr.asteps }}.H ; BNE LR1 {{ cr.a_end }} group ;;
    HALT ;;
