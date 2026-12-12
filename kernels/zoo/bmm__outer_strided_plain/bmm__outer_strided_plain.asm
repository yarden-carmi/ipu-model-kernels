{# Keep M on the vector lanes. Stream A's K rows one ahead and keep the
   packed RHS row in R0 for both output columns. #}
{% macro product(first) -%}
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR12 1 ;
{%- endmacro %}

{% macro chunk(tag, count, base, first) %}
    SET LR12 {{ base }} ; SET LR13 {{ base }} ; LD.MULT.CYCLIC LR8 {{ cr.a_vectors }} LR0 ;;
    DEC LR12 1 ;
    {% if count > 2 %}INC LR13 {{ count - 3 }} ;{% endif %}
    {{ 'ADD LR8 LR8 ' ~ cr.mt ~ ' ;' if count > 1 else '' }} ;;
    {{ product(first) }} {% if count > 1 %}LD.MULT.CYCLIC LR8 {{ cr.a_vectors }} LR0 ;{% endif %} ;;
    {% if count > 2 %}
{{ tag }}_mac:
    {{ product(false) }} ADD LR8 LR8 {{ cr.mt }} ; LD.MULT.CYCLIC LR8 {{ cr.a_vectors }} LR0 ; BLT.S LR12 LR13 {{ tag }}_mac ;;
    {% endif %}
    {% if count > 1 %}{{ product(false) }} ;;
    {% endif %}
{% endmacro %}

{% macro store(tag) %}
    {% if m > 128 and m % 128 %}
    BNE LR10 CR1 {{ tag }}_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.mt }} ; DEC LR11 1 ; B {{ tag }}_stored ;;
{{ tag }}_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ 'H' if m <= 128 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.mt }} ; DEC LR11 1 ;;
{{ tag }}_stored:
{% endmacro %}

{# The contiguous heads view crosses the stored M dimension every
   in0_d2/k logical rows. Gather each logical M tile once for all N. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 {{ cr.b }} ; SET LR14 CR0 ;;
gather_head:
    SET LR12 {{ cr.mt }} ;;
gather_tile:
    SET LR7 CR0 ;;
    BNE LR12 CR1 gather_full ;;
    INC LR7 {{ (m-1)%128+1 }} ; B gather_width ;;
gather_full:
    INC LR7 128 ;;
gather_width:
    SET LR4 CR0 ; SET LR9 LR3 ; DEC LR7 1 ;;
gather_k:
    ADD LR5 LR2 LR4 ; SET LR6 LR1 ; SET LR8 CR0 ;;
    ADD LR10 LR11 LR4 ; DEC LR8 1 ;;
    ADD LR10 LR10 LR14 ;;
gather_m:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.gather_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.gather_ds }}.L ; INC LR8 1 ; BNE LR5 LR10 gather_step ;;
    {% if in0_d1 <= 128 %}
    SUB LR5 LR5 LR11 ; INC LR6 1 ; B gather_next ;;
    {% else %}
    SUB LR5 LR5 LR11 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 gather_next ;;
    INC LR5 1 ; INC LR10 1 ; B gather_next ;;
    {% endif %}
gather_step:
    ADD LR5 LR5 LR15 ;;
gather_next:
    BLT.S LR8 LR7 gather_m ;;
    BEQ LR12 CR1 gather_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.a_vectors }} LR9 ; B gather_written ;;
gather_tail:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.a_vectors }} LR9 ;;
gather_written:
    ADD LR9 LR9 {{ cr.mt }} ; ADD LR4 LR4 {{ cr.gather_ds }}.H ;;
    BLT.S LR4 LR15 gather_k ;;
    SUB LR4 LR4 {{ cr.gather_ds }}.H ; SET LR1 LR6 ; INC LR3 1 ;;
    SUB LR14 LR10 LR11 ;;
    SUB LR14 LR14 LR4 ;;
    SUB LR2 LR5 LR4 ; DEC LR12 1 ;;
    BNE LR12 CR0 gather_tile ;;
    DEC LR13 1 ; SUB LR3 LR9 {{ cr.mt }} ;;
    INC LR3 1 ; BNE LR13 CR0 gather_head ;;

    SET LR0 CR0 ; SET LR1 {{ cr.b }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    SET LR7 LR2 ; SET LR10 {{ cr.mt }} ;;
m_tile:
    SET LR5 LR3 ; SET LR9 LR4 ; SET LR11 {{ cr.n }} ;;
    SUB LR9 LR9 {{ cr.mt }} ;;
column:
    SET LR8 LR7 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% if k <= 128 %}
    {{ chunk('lower', k, 'CR0', true) }}
    INC LR5 1 ;;
    {{ store('lower') }}
    {% if in1_d3 <= 64 %}
    BEQ LR11 CR0 tile_end ;;
    SET LR8 LR7 ;;
    {{ chunk('upper', k, cr.k, true) }}
    {{ store('upper') }}
    {% endif %}
{% else %}
    SET LR6 LR5 ; SET LR15 {{ cr.chunks }} ;;
    {{ chunk('first', 128, 'CR0', true) }}
    DEC LR15 1 ;;
    BEQ LR15 CR1 last_chunk ;;
full_chunk:
    INC LR6 1 ; ADD LR8 LR8 {{ cr.mt }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {{ chunk('full', 128, 'CR0', false) }}
    DEC LR15 1 ;;
    BNE LR15 CR1 full_chunk ;;
last_chunk:
    INC LR6 1 ; ADD LR8 LR8 {{ cr.mt }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {{ chunk('last', (k-1)%128+1, 'CR0', false) }}
    ADD LR5 LR5 {{ cr.chunks }} ;;
    {{ store('wide') }}
{% endif %}
    BNE LR11 CR0 column ;;
tile_end:
    INC LR4 1 ; INC LR7 1 ; DEC LR10 1 ;;
    BNE LR10 CR0 m_tile ;;
    SET LR2 LR8 ; SET LR3 LR5 ; DEC LR1 1 ;;
    INC LR2 1 ; SET LR4 LR9 ;;
    INC LR4 1 ; BNE LR1 CR0 head ;;
    HALT ;;
