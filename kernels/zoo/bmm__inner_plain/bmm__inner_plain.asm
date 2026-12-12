{# A row and a B column share the K lanes. Hold A's current chunk
   in a cyclic slot and stream B columns one word ahead. #}
{% macro dot(width, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ width }}
{%- endmacro %}

{% macro columns(tag, width, first, next) %}
{{ tag }}:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; SET LR8 LR6 ; SET LR7 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR7 1 ; BEQ LR9 CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ dot(width, first) }} ; ADD LR8 LR8 {{ cr.chunks }} ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR7 1 ; BLT.S LR7 LR12 {{ tag }}_loop ;;
{{ tag }}_last:
    {{ dot(width, first) }} ; INC LR7 1 ; {% if next == 'more' %} INC LR10 1 ; INC LR6 1 ; B advance {% else %} B store {% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR9 {{ cr.n }} ; SET LR13 LR2 ;;
tile:
    SET LR10 LR1 ; SET LR6 LR13 ; SET LR11 LR9 ; BLE.S LR9 LR15 width_ready ;;
    SET LR11 LR15 ;;
width_ready:
    SET LR12 LR11 ;;
    DEC LR12 3 ; SET LR11 {{ cr.arows }} ;;
    BEQ LR11 CR1 first_tail ;;
    {{ columns('first_full', 'L', true, 'more') }}
advance:
    DEC LR11 1 ;;
    BEQ LR11 CR1 more_tail ;;
    {{ columns('more_full', 'L', false, 'more') }}
    {{ columns('more_tail', 'H', false, 'store') }}
    {{ columns('first_tail', 'H', true, 'store') }}

store:
    BGT.S LR9 LR15 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR5 1 ;;
    INC LR4 1 ; BLT.S LR5 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR13 LR13 LR14 ; DEC LR9 128 ;;
    INC LR4 1 ; B tile ;;
