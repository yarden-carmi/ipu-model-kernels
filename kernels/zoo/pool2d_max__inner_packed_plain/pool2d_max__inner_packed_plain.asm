{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds ~ '.L' %}
{% set height = out0_d2 %}
{% set width = out0_d3 %}
{% macro tap(slot, first=false, mask=8) -%}
MULT.RC.VE LR{{ slot }} CR1 0 LR{{ mask }} {{ full }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load(slot) -%}
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR{{ slot }} ; INC LR0 1
{%- endmacro %}
{% macro pooled(row) -%}
ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ q }} {{ cr.pooled }} LR{{ row }}
{%- endmacro %}
{% macro horizontal(tail='') %}
    {{ tap(15, true) }} ; SET LR4 LR14 ; INC LR14 1 ;;
    {{ tap(6, mask=9) }} ;;
    {{ tap(7) }} ; {{ pooled(4) }} {{ tail }} ;;
{% endmacro %}
{% macro window(prev, odd, tail='') %}
    {% if prev is not none %}
    {{ tap(prev, true) }} ; {{ load(3) }} ;;
    {% endif %}
    {{ tap(3, prev is none) }} ; {{ load(odd) }} {% if prev is not none %}; INC LR2 1{% endif %} ;;
    {{ tap(odd) }} ; {{ pooled(2) }} {% if prev is not none %}; LD.MULT.CYCLIC LR14 {{ cr.pooled }} LR15{% endif %} ;;
    {% if prev is not none %}{{ horizontal(tail) }}{% endif %}
{% endmacro %}

{% macro tile(t, n) %}
    {% for y in range(n) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
    {% if loop.first %}; SET LR4 {{ cr.dst_lo if t % 2 else cr.dst_hi }} ; SET LR5 {{ cr.dst_hi if t % 2 else cr.dst_lo }}
    {% else %}; ADDBI LRD4 2{% endif %}
    {% if loop.last %}; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tiles }} LR1{% endif %}
    {% if t != 3 or not loop.last %}; LD.MULT R0 LR7 {{ cr.pooled }} ; INC LR7 1{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro read_tile(row, slot) -%}
LD.MULT.CYCLIC LR{{ row }} {{ cr.tiles }} LR{{ slot }}
{%- endmacro %}
{% macro extract(slot, mode, offset) -%}
MULT.RC.VE LR{{ slot }} CR1 0 LR8 {{ full }} {{ q }} ; ACC.STRIDE {{ mode }} LR{{ offset }}
{%- endmacro %}
{% macro gather(cols, a, b, load_tail='', branch=false) %}
    {% for x in range(cols) %}
    {% set mode = '32 ' ~ ('on_inv' if x % 2 else 'on') ~ ' ' ~ ('on_inv' if x >= 2 else 'on') %}
    {{ extract(a, mode, 8) }} {% if loop.first %}{{ load_tail }}{% endif %} ;;
    {{ extract(b, mode, 3) }} ; INC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12
    {% if loop.last and branch %}; INC LR11 16 ; BLT.S LR11 {{ cr.limits }}.H x_group{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro transpose(cols, branch=false) %}
    {# Scatter into four 8x16 tiles. Within a half, pairs of columns
       are interleaved; odd tiles exchange the two column groups. #}
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR1 CR0 ;;
    SET LR7 CR0 ; DEC LR1 1 ; LD.MULT R0 LR8 {{ cr.pooled }} ;;
    ADDB LRD2 LR11 ;;
    {% for t in range(4) %}{{ tile(t, [16, height - t * 16] | min) }}{% endfor %}

    {# The cyclic windows stitch the upper half of an even tile to
       the lower half of its successor, in increasing y order. #}
    {{ read_tile(8, 8) }} ; SET LR3 CR1 ; SET LR7 LR10 ;;
    {{ read_tile(3, 9) }} ; SET LR2 CR1 ; INC LR7 64 ;;
    INC LR2 1 ; SET LR6 CR0 ; {{ read_tile(2, 10) }} ;;
    INC LR6 64 ; {{ read_tile(1, 15) }} ;;
    {{ gather([cols, 4] | min, 6, 7, branch=branch and cols <= 4) }}

    {% if cols > 4 %}
    {# Merge the complementary halves once, shared by four columns. #}
    {{ extract(8, '64 off on', 8) }} ;;
    {{ extract(9, '64 off on_inv', 2) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tiles }} LR8 ;;
    {{ extract(10, '64 off on', 8) }} ; {{ read_tile(8, 8) }} ;;
    {{ extract(15, '64 off on_inv', 2) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tiles }} LR3 ;;
    {{ gather(cols - 4, 8, 9, '; ' ~ read_tile(3, 9), branch) }}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; DEC LR12 1 ;;
    DEC LR0 1 ;;
channel:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR3 128 ;;
    ADD LR10 LR3 LR3 ;;
    ADD LR15 LR10 LR3 ;;
    SET LR6 LR15 ; SET LR7 LR15 ; {{ load(3) }} ;;
    DEC LR6 1 ; INC LR7 1 ;;
    {{ window(none, 8) }}
pool_pair:
    {{ window(8, 10) }}
    {% set end = cr.limits ~ '.L' if height % 2 else cr.rows ~ '.H' %}
    {{ window(10, 8, '; BLT.S LR2 ' ~ end ~ ' pool_pair') }}
    {% if height % 2 == 0 %}{{ window(8, 10) }}{% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.pooled }} LR15 ;;
    {{ horizontal('; SET LR11 CR0') }}
    SET LR9 LR3 ;;
x_group:
    {{ transpose(8, true) }}
    {% if width % 8 %}{{ transpose(width % 8) }}{% endif %}
    INC LR13 1 ; SET LR9 CR1 ; BLT.S LR13 {{ cr.rows }}.L channel ;;
    HALT ;;
