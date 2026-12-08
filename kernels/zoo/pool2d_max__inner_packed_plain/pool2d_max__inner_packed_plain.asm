{% set ip = (128 // in0_d3) if in0_d3 <= 128 and in0_d2 % (128 // in0_d3) == 0 else 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(index, first=false) -%}
MULT.RC.VE {{ index }} CR1 0 {{ 'LR8' if index in ['LR4', 'LR6'] else 'LR0' }} {{ cr.maxds }}.L {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro store() -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
{% macro scratch(slot, spec=ds) -%}
ACTIVATE.QUANTIZE identity {{ spec }} {{ q }} {{ cr.window }} {{ slot }}
{%- endmacro %}
{% macro stride(slot, dest) -%}
MULT.VE {{ slot }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.STRIDE 64 on off {{ dest }}
{%- endmacro %}
{% macro vector_pair() %}
    {{ tap('LR0', true) }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ; INC LR3 2 ;;
    {{ tap('LR4') }} ;;
    {{ tap('LR5') }} ;;
    {{ tap('LR6') }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% if ip == 1 %}
    SET LR3 CR0 ; SET LR4 CR1 ; SET LR5 CR0 ;;
    SET LR6 CR1 ; SET LR7 CR1 ; INC LR5 128 ;;
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    INC LR6 128 ; INC LR7 1 ; DEC LR3 1 ;;
{% if in0_d3 <= 128 %}
{# Keep two row slots, and prefetch the next top row while decimating. #}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
row:
    {{ vector_pair() }} ; {{ scratch('LR0', cr.window_ds ~ '.L') }} ; INC LR1 2 ; INC LR2 1 ;;
    LD.MULT R0 LR0 {{ cr.window }} ; BLT.S LR2 {{ cr.last }} more ;;
    {{ stride('LR0', 'LR0') }} ; {{ store() }} ;;
    HALT ;;
more:
    {{ stride('LR0', 'LR0') }} ; {{ store() }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR0 LR4 row ;;
{% else %}
{# Reduce both 128-lane tiles, then assemble their even lanes in one row. #}
    DEC LR1 3 ;;
row:
    {% for tile in range(2) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 {{ 3 if loop.first else 1 }} ;;
    {{ tap('LR0', true) }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ; INC LR3 {{ 3 if loop.first else 1 }} ;;
    {{ tap('LR4') }} ;;
    {{ tap('LR5') }} ;;
    {{ tap('LR6') }} ; {{ scratch('LR0' if loop.first else 'LR4', ds if loop.first else cr.tail_ds ~ '.L') }} ;;
    {% endfor %}
    LD.MULT R0 LR0 {{ cr.window }} ; INC LR2 1 ;;
    {{ stride('LR0', 'LR0') }} ; LD.MULT R1 LR4 {{ cr.window }} ;;
    {{ stride('LR5', 'LR7') }} ; {{ store() }} ; BLT.S LR2 {{ cr.last }} row ;;
    HALT ;;
{% endif %}
{% else %}
{# Other two-row packs can have an unaligned bottom row. #}
{% macro scan(first, offset) %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; {% if offset %}INC LR4 {{ offset - 1 }}{% else %}DEC LR4 1{% endif %} ;;
scan_{{ first }}:
    MULT.EE LR4 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{{ '.FIRST' if first else '' }} LR3 {{ cr.one }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 1 ; BLT.S LR3 LR5 scan_{{ first }} ;;
{% endmacro %}
    SET LR5 CR0 ;;
    INC LR5 {{ out0_d3 - 1 }} ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ scan(true, 0) }}
    {{ scan(false, in0_d3) }}
    {{ store() }} ; INC LR1 1 ; BLT.S LR2 {{ cr.last }} row ;;
    HALT ;;
{% endif %}
