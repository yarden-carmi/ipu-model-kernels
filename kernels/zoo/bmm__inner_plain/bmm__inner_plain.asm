{# Keep group/head/row/output-tile traversal. With K on both inputs'
   lanes, reduce a full K chunk per multiply instead of broadcasting A. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR15 128 ; DEC LR13 1 ;;
group:
    SET LR2 LR1 ; SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 {{ cr.mh }}.L ;;
row:
    SET LR3 LR2 ; SET LR6 {{ cr.n }} ;;
tile:
    SET LR7 LR6 ; SET LR8 LR14 ; SET LR10 {{ cr.k_config }}.L ;;
    BLE.S LR7 LR15 width_ready ;;
    SET LR7 LR15 ;;
width_ready:
    SET LR12 LR7 ;;
    DEC LR12 2 ; BEQ LR10 CR1 first_tail ;;

{% macro dot(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ half }}
{%- endmacro %}
{% macro chunk(tag, half, first, tail, repeat=false) %}
{{ tag }}:
    SET LR11 CR0 ; SET LR9 LR3 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; DEC LR11 1 ; BEQ LR11 LR12 {{ tag }}_last ;;
{{ tag }}_inner:
    {{ dot(half, first) }} ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; BLT.S LR11 LR12 {{ tag }}_inner ;;
{{ tag }}_last:
    {{ dot(half, first) }} ; INC LR11 1 ;
    {% if tail %} B store ;; {% else %} INC LR8 1 ; INC LR3 1 ;; DEC LR10 1 ; {% if repeat %} B more_dispatch ; {% endif %} ;; {% endif %}
{% endmacro %}
    {{ chunk('first_full', cr.ds ~ '.L', true, false) }}
more_dispatch:
{# Unroll the short chunk loop in groups of three after the first chunk.
   Check the remaining count at every boundary for arbitrary K tails. #}
{% for i in range(3) %}
    BEQ LR10 CR1 more_tail ;;
    {{ chunk('more_full_' ~ i, cr.ds ~ '.L', false, false, loop.last) }}
{% endfor %}
    {{ chunk('first_tail', cr.k_config ~ '.H', true, true) }}
    {{ chunk('more_tail', cr.k_config ~ '.H', false, true) }}

{% macro output(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endmacro %}
store:
    BGT.S LR6 LR15 full ;;
    {{ output('H') }}
    ADD LR14 LR14 {{ cr.stride }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 row ;;
    ADD LR2 LR2 {{ cr.head_rows }} ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;
full:
    {{ output('L') }}
    {# LR9 points to the last column in the final K chunk. #}
    DEC LR6 128 ; SUB LR3 LR9 {{ cr.k_config }}.L ;;
    INC LR3 1 ; ADD LR3 LR3 {{ cr.stride }}.L ; B tile ;;
