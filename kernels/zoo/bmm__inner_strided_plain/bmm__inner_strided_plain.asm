{# Keep the seed's batch/row/tile/K-chunk traversal. Hold the query
   chunk in a cyclic slot while streaming all keys for the output tile. #}
{% set cached = k <= 256 %}
{% macro dot(first, half) -%}
MULT.RC.VV {{ 'LR1' if cached and not first else 'LR0' }} R0 0 LR0 {{ cr.kds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR13 {{ cr.kds }}.{{ half }}
{%- endmacro %}
{% macro sweep(tag, first, half, target) %}
{{ tag }}:
    SET LR6 LR9 ; SET LR13 CR0 {% if not cached %}; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0{% endif %} ;;
    DEC LR13 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BEQ LR2 LR15 {{ tag }}_last ;;
{{ tag }}_columns:
    {{ dot(first, half) }} ; INC LR13 1 ; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR13 LR2 {{ tag }}_columns ;;
{{ tag }}_last:
    {{ dot(first, half) }} ; INC LR13 1 ; B {{ target }} ;;
{% endmacro %}
{% macro store(half) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.b }} ; SET LR3 {{ cr.plane }} ; DEC LR4 1 ;;
    SET LR15 CR0 ;;
    DEC LR15 2 ;;
batch:
    SET LR7 LR1 ; SET LR8 {{ cr.m }} ;;
{% if cached and k > 128 %}
    SET LR1 CR0 ;;
    INC LR1 128 ;;
{% endif %}
row:
    SET LR10 LR3 ; SET LR14 {{ cr.tiles }} {% if cached %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0{% endif %} ;;
{% if cached and k > 128 %}
    ADD LR11 LR7 CR1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR1 ;;
{% endif %}
tile:
    SET LR11 LR7 ; SET LR9 LR10 ; SET LR12 {{ cr.chunks }} ;;
    SET LR2 {{ cr.bounds }}.L ; BNE LR14 CR1 full_width ;;
    SET LR2 {{ cr.bounds }}.H ;;
full_width:
    DEC LR2 2 ;;
dispatch:
    BEQ LR12 CR1 first_tail ;;
    {{ sweep('first_full', true, 'L', 'advance') }}
    {{ sweep('first_tail', true, 'H', 'tile_end') }}
advance:
    INC LR11 1 ; INC LR9 1 ; DEC LR12 1 ;;
    BEQ LR12 CR1 more_tail ;;
    {{ sweep('more_full', false, 'L', 'advance') }}
    {{ sweep('more_tail', false, 'H', 'tile_end') }}
tile_end:
    BEQ LR14 CR1 row_end ;;
    {{ store('L') }} ; INC LR4 1 ; ADD LR10 LR10 {{ cr.tilestep }} ; DEC LR14 1 ; B tile ;;
row_end:
    {{ store('H') }} ; INC LR4 1 ; DEC LR8 1 ; ADD LR7 LR7 {{ cr.pitch }} ; BNE LR8 CR1 row ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR1 LR3 {{ cr.plane }} ;;
    ADD LR3 LR1 {{ cr.plane }} ; B batch ;;
done:
    HALT ;;
