{# Keep the group/head traversal and streamed products, but reduce K in
   lanes so the producer's A rows can be read directly. Each A chunk stays
   resident while all columns contribute to their own accumulator lanes. #}
{% macro product(first, half) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.width }}.{{ half }}
{%- endmacro %}

{% macro columns(tag, first, half='L', finish=false) %}
{{ tag }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR9 LR12 ; SET LR7 CR0 ; SET LR10 {{ cr.cols }}.L ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR7 1 ; BEQ LR10 CR1 {{ tag }}_last ;;
{{ tag }}_stream:
    {{ product(first, half) }} ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.rhs_stride }} ; INC LR7 1 ; DEC LR10 1 ; BNE LR10 LR1 {{ tag }}_stream ;;
{{ tag }}_last:
    {{ product(first, half) }} ; INC LR7 1 ; INC LR5 1 ; INC LR12 1 ;;
    DEC LR8 1 {% if finish %}; B stored {% endif %};;
{% endmacro %}

    SET LR1 CR1 ; SET LR13 {{ cr.rhs_start }} ;;
    INC LR1 1 ;;
group:
    SET LR2 LR13 ; SET LR11 LR3 ;;
head:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR8 {{ cr.chunks }} ; SET LR12 LR2 ;;
    BEQ LR8 CR1 tail_first ;;
    {{ columns('first', true) }}
more_dispatch:
    BEQ LR8 CR1 tail_more ;;
    {{ columns('more', false) }}
    B more_dispatch ;;
    {{ columns('tail_first', true, 'H', true) }}
    {{ columns('tail_more', false, 'H') }}
stored:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.cols }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR2 LR2 {{ cr.head_advance }} ; DEC LR11 1 ; BNE LR11 CR1 head ;;
    ADD LR13 LR13 {{ cr.group_advance }} ; DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
