{% set tiles = (in0_d3 + 127) // 128 %}
{% set groups = out0_d1 // 8 %}
{% set tail = out0_d1 % 8 %}
{% set packed_rows = groups + (1 if tail else 0) %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro mul() -%}
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }}
{%- endmacro %}
{% macro tap(index, first=false) -%}
    MULT.RC.VE {{ index }} CR1 0 LR10 {{ full }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{# Reduce all windows of one input tile in parallel. Its even lanes are
   extracted directly by the first transpose pass. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR1 ; SET LR12 CR0 ;;
    SET LR13 CR1 ; INC LR12 128 ; INC LR1 {{ tiles }} ;;
    INC LR13 128 ; DEC LR0 1 ; DEC LR1 1 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR10 ; INC LR0 1 ;;
pool:
    {% for t in range(tiles) %}
    {{ tap('LR10', true) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ; INC LR1 1 ;;
    {{ tap('LR11') }} ;;
    {{ tap('LR12') }} ;;
    {{ tap('LR13') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR10 ; INC LR2 1 ; INC LR0 {{ tiles + 1 if loop.last else 1 }}{% if loop.last %} ; INC LR1 {{ tiles }} ; BLT.S LR2 LR15 pool{% endif %} ;;
    {% endfor %}

{# Pack up to eight channel rows into an 8x8 tile in channel-major order. #}
{% macro pack_group(n, branch=false, label='') %}
    LD.MULT R0 LR1 {{ cr.pooled }} ; ADD LR1 LR1 {{ cr.plane }} ; SET LR6 {{ cr.unit_lo }} ; SET LR7 {{ cr.unit_hi }} ;;
    {% for c in range(n) %}
    {{ mul() }} ; ACC.RESHAPE LRD4 LRD6 0{% if c %} ; ADDBI LRD6 8{% endif %}{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.pooled }} ; ADD LR1 LR1 {{ cr.plane }}{% else %} ; ACTIVATE.QUANTIZE identity {{ cr.full if n == 8 else cr.valid }}.H {{ q }} {{ cr.packed }} LR2 ; INC LR2 1{% if branch %} ; BLT.S LR2 LR3 {{ label }}{% endif %}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro block(label, width) %}
    SUB LR1 LR0 {{ cr.plane }} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; DEC LR3 2 ;;
    {% if groups > 0 %}
    {% if groups > 1 %}INC LR3 {{ groups }} ;;{% endif %}
{{ label }}_pack:
    {{ pack_group(8, groups > 1, label ~ '_pack') }}
    {% endif %}
    {% if tail %}{{ pack_group(tail) }}{% endif %}
    SET LR10 {{ cr.stride_lo }} ; SET LR11 LR8 ; SET LR2 CR0 ;;
    {% for pixel in range(width) %}
    {# Read one column from each packed tile into the final channel lanes. #}
    {% if pixel == 0 or packed_rows == 1 %}
    SET LR12 {{ cr.unit_lo }} ; SET LR13 {{ cr.unit_hi }}{% if pixel %} ; ADDBI LRD10 1{% endif %} ; LD.MULT R0 LR2 {{ cr.packed }} ;;
    {% endif %}
    {% for g in range(packed_rows) %}
    {{ mul() }} ; ACC.RESHAPE LRD10 LRD12 0{% if g %} ; ADDBI LRD12 8{% elif pixel and packed_rows > 1 %} ; ADDBI LRD12 {{ -8 * (packed_rows - 1) }} ; ADDBI LRD10 1{% endif %}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.packed }}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR2 CR0{% if pixel < width - 1 and packed_rows > 1 %} ; LD.MULT R0 LR2 {{ cr.packed }}{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    DEC LR9 1 ;;
spatial:
{% for t in range(tiles) %}
    {% set width = [64, out0_d3 - 64 * t] | min %}
    {% set blocks = width // 8 %}
    {% set rem = width % 8 %}
    SET LR4 {{ cr.even_lo }} ; SET LR5 {{ cr.even_hi }} ;;
    {% if blocks %}
tile_{{ t }}_block:
    {{ block('tile_' ~ t ~ '_full', 8) }}
    {# Compare the packed source indices before advancing to the next block. #}
    SET LR3 {{ cr.even_lo }} ;;
    {% if blocks > 1 %}ADDBI LRD2 {{ (blocks - 1) * 16 }} ;;{% endif %}
    {% if blocks > 1 or rem %}ADDBI LRD4 16{% if blocks > 1 %} ; BLT.S LR4 LR3 tile_{{ t }}_block{% endif %} ;;{% endif %}
    {% endif %}
    {% if rem %}{{ block('tile_' ~ t ~ '_tail', rem) }}{% endif %}
    INC LR0 1 ;;
{% endfor %}
    BLT.S LR0 LR14 spatial ;;
    HALT ;;
