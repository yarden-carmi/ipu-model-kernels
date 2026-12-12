{# Keep the seed's streamed MAC and group/head traversal, but reduce along
   the producer's K lanes. One RHS chunk stays live across a span of queries
   in the current packed output row. #}
{% macro mac(half, first) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{% macro chunk(tag, half, first) %}
{{ tag }}:
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR9 LR5 ; SET LR7 LR2 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR9 1 ;;
    BLT.S LR6 LR9 {{ tag }}_last ;;
{{ tag }}_rows:
    {{ mac(half, first) }} LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.strides }}.L ; INC LR9 1 ; BLT.S LR9 LR6 {{ tag }}_rows ;;
{{ tag }}_last:
    {{ mac(half, first) }} INC LR9 1 ; INC LR2 1 ; INC LR8 1 ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [14, 7, 0] %}
{% if value >= 2**(shift+7) %}
{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
{% endif %}
{% if (value // 2**shift) % 128 %}
    INC {{ reg }} {{ (value // 2**shift) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR3 {{ cr.gap }} ; DEC LR4 1 ;;
group:
    {{ number('LR13', in0_d1) }}
head:
    SET LR12 LR2 ; SET LR14 {{ cr.n }} ; SET LR5 CR0 ;;
pack:
    SET LR11 CR0 ;;
    INC LR11 4 ;;
column:
    SET LR1 {{ cr.m }} ; SET LR2 LR12 ;;
span:
    SET LR15 CR0 ; ADD LR6 LR5 LR1 ; SET LR8 LR3 ;;
    INC LR15 128 ;;
    BLT.S LR6 LR15 span_end ;;
    SET LR6 LR15 ;;
span_end:
    SUB LR15 LR6 LR5 ; DEC LR6 3 ; SET LR10 {{ cr.chunk_config }}.L ;;
    SUB LR1 LR1 LR15 ;;
{% if k > 128 %}
    {{ chunk('first', 'L', true) }}
    DEC LR10 1 ;;
more:
    BEQ LR10 CR1 tail ;;
    {{ chunk('middle', 'L', false) }}
    DEC LR10 1 ; B more ;;
{% endif %}
    {{ chunk('tail', 'H', k <= 128) }}
    SET LR5 LR9 ; ADD LR7 LR7 {{ cr.strides }}.L ;;
    SUB LR2 LR7 {{ cr.chunk_config }}.L ;;
    INC LR5 1 ; INC LR2 1 ;;
    BEQ LR1 CR0 column_end ;;
    {{ store(cr.ds ~ '.L') }} SET LR5 CR0 ; B span ;;
column_end:
    DEC LR14 1 ; DEC LR11 1 ; ADD LR3 LR3 {{ cr.strides }}.H ;;
    BEQ LR14 CR0 head_end ;;
    BEQ LR11 CR0 pack_end ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BNE LR5 LR15 column ;;
    {{ store(cr.ds ~ '.L') }} SET LR5 CR0 ; B column ;;
pack_end:
    {{ store(cr.out_ds ~ '.L') }} SET LR5 CR0 ; B pack ;;
head_end:
    {{ store(cr.out_ds ~ '.H') }} DEC LR13 1 ;;
{% set skipped = (4*m+127)//128 - (((n-1)%4+1)*m+127)//128 %}
{% if skipped %}
    {# An incomplete group still reserves the same physical stride. #}
    {{ number('LR15', skipped) }}
pad_group:
    ACTIVATE.QUANTIZE identity {{ cr.chunk_config }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; DEC LR15 1 ; BNE LR15 CR1 pad_group ;;
{% endif %}
    BEQ LR4 {{ cr.out_end }} done ;;
    BNE LR13 CR0 head ;;
    ADD LR3 LR3 {{ cr.gap }} ; B group ;;
done:
    HALT ;;
