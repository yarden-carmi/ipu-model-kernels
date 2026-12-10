{# The RHS transpose is a view: its stored rows are already K vectors.
   Keep the original vector product and per-output AGG reduction, but walk
   contiguous K chunks before advancing the output column. #}
{% set chunks = (k + 127) // 128 %}
{% set single = b == 1 and m == 1 and n == 1 %}
{% set activation = act_out0 | default('identity') %}
{% macro store(half) -%}
ACTIVATE.QUANTIZE {{ activation }} {{ cr.out_width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6
{%- endmacro %}
{% macro load_b() -%}
LD.MULT R0 LR11 {{ cr.in1 }}
{%- endmacro %}
{% macro mac(half, first) -%}
MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }}
{%- endmacro %}
{% macro dot(tag, finish='') %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0{% if not single %} ; INC LR7 1{% endif %}{% if chunks > 1 %} ; SET LR9 LR5{% endif %} ;;
    {{ load_b() }} {% if chunks > 1 %}; INC LR9 1{% endif %}{% if chunks > 32 %}; SET LR10 {{ cr.middle }}{% endif %} ;;
{% if chunks <= 32 %}
    {% for i in range(chunks - 1) %}
    {{ mac('L', i == 0) }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR11 1 ;;
    {{ load_b() }}{% if i < chunks - 2 %} ; INC LR9 1{% endif %} ;;
    {% endfor %}
{% else %}
    {{ mac('L', true) }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR11 1 ;;
{{ tag }}_middle:
    {{ load_b() }} ; INC LR9 1 ;;
    {{ mac('L', false) }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR11 1 ; DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_middle ;;
    {{ load_b() }} ;;
{% endif %}
    {{ mac('H', chunks == 1) }}{% if not single %} ; INC LR11 1{% endif %}{{ finish }} ;;
{% endmacro %}
{% macro columns(tag, half) %}
    SUB LR7 LR0 CR1 ; SET LR8 {{ cr.columns }}.{{ half }} ;;
{{ tag }}:
    {{ dot(tag, ' ; DEC LR8 1 ; BNE LR8 CR1 ' ~ tag) }}
    {{ store(half) }} ;;
{% endmacro %}
{% if single %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR7 CR0 ; SET LR6 CR0 ;;
    {{ dot('scalar') }}
    {{ store('H') }} ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR5 CR0 ; SET LR6 CR0 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR11 LR2 {% if n > 128 %}; SET LR12 {{ cr.full_tiles }}{% endif %} ;;
{% if n > 128 %}
tile:
    {{ columns('full', 'L') }}
    INC LR6 1 ; DEC LR12 1 ; BNE LR12 CR1 tile ;;
{% endif %}
    {{ columns('tail', 'H') }}
    INC LR6 1 ; ADD LR5 LR5 {{ cr.arows }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    SET LR2 LR11 ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
{% endif %}
