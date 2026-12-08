{% set packed = in0_d3 <= 64 %}
{% set height = out0_d2 %}
{% set width = out0_d3 %}
{% set tiles = (height + 7) // 8 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.valid ~ '.L' %}
{% macro tap(index, first=false) -%}
MULT.RC.VE LR{{ index }} CR1 0 LR11 {{ ds }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro reshape() -%}
MULT.VE LR11 CR1 0 LR11 {{ ds }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
{%- endmacro %}
{% macro scratch_store(base, ptr) -%}
ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ base }} LR{{ ptr }}
{%- endmacro %}

{# Each tile has eight columns, with sixteen slots per column. In the
   packed path two reshapes put the input rows into even and odd slots;
   a single shifted MAX then pools all eight columns of the tile. #}
{% macro transpose_tile(count, last) %}
    SET LR4 {{ cr.tile_lo }} ; SET LR5 {{ cr.tile_hi }} ; LD.MULT R0 LR6 {{ cr.pooled }} ; INC LR6 1 ;;
    {% for y in range(count) %}
    {{ reshape() }}{% if not loop.first %} ; ADDBI LRD4 {{ 1 if packed else 2 }}{% if packed %} ; ADDBI LRD2 -{{ in0_d3 }}{% endif %}{% endif %}
    {% if not packed %}
    {% if not loop.last %} ; LD.MULT R0 LR6 {{ cr.pooled }} ; INC LR6 1
    {% else %} ; {{ scratch_store(cr.tiles, 7) }} ; INC LR7 1{% endif %}
    {% endif %} ;;
    {% if packed %}
    {{ reshape() }} ; ADDBI LRD2 {{ in0_d3 }} ; ADDBI LRD4 1
    {% if not loop.last %} ; LD.MULT R0 LR6 {{ cr.pooled }} ; INC LR6 1
    {% else %} ; {{ scratch_store(cr.tiles, 7) }}{% endif %} ;;
    {% if loop.last %}ADDBI LRD2 -{{ in0_d3 }} ;;{% endif %}
    {% endif %}
    {% endfor %}
    {% if packed %}
    LD.MULT.CYCLIC LR7 {{ cr.tiles }} LR11 ;;
    {{ tap(11, true) }} ;;
    {{ tap(13) }} ; {{ scratch_store(cr.tiles, 7) }} ;;
    {% if not last %}INC LR7 1 ;;{% endif %}
    {% endif %}
{% endmacro %}

{% macro group(columns, label) %}
    SET LR2 {{ cr.step_lo }} ; SET LR3 {{ cr.step_hi }} ; SET LR6 CR0 ;;
    ADDB LRD2 LR8 ; SET LR7 CR0 ;;
    DEC LR6 1 {% if not packed %}; DEC LR7 1{% endif %} ;;
    {% for t in range(tiles) %}
    {{ transpose_tile([8, height - t * 8] | min, loop.last) }}
    {% endfor %}
    SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ 16 * (columns - 1) }} ;;
gather_{{ label }}:
    SET LR2 {{ cr.step_lo }} ; SET LR3 {{ cr.step_hi }} ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    ADDB LRD2 LR9 ; SET LR4 {{ cr.seq_lo }} ; LD.MULT R0 LR7 {{ cr.tiles }} ; INC LR7 1 ;;
    SET LR5 {{ cr.seq_hi }} ;;
    {% for t in range(tiles) %}
    {{ reshape() }}{% if not loop.first %} ; ADDBI LRD4 8{% endif %}
    {% if not loop.last %} ; LD.MULT R0 LR7 {{ cr.tiles }} ; INC LR7 1
    {% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR9 16 ; BLT.S LR9 LR15 gather_{{ label }}{% endif %} ;;
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ; SET LR13 CR1 ;;
    INC LR12 128 ; DEC LR10 1 ; SET LR14 CR0 ;;
    INC LR14 129 ; DEC LR0 1 ;;
channel:
    SET LR6 CR0 ; SET LR8 CR0 ;;
    DEC LR6 1 ;;
pool:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR11 ; INC LR0 1 ;;
    {{ tap(11, true) }}{% if not packed %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR12 ; INC LR0 1{% endif %} ;;
    {{ tap(13) }}{% if packed %} ; {{ scratch_store(cr.pooled, 6) }} ; INC LR6 1{% if height > 1 %} ; BLT.S LR6 {{ cr.limits }}.H pool{% endif %}{% endif %} ;;
    {% if not packed %}
    {{ tap(12) }} ;;
    {{ tap(14) }} ; {{ scratch_store(cr.pooled, 6) }} ; INC LR6 1{% if height > 1 %} ; BLT.S LR6 {{ cr.limits }}.H pool{% endif %} ;;
    {% endif %}
    {% if width >= 8 %}
full_group:
    {{ group(8, 'full') }}
    INC LR8 16 ; SET LR15 CR0 ;;
    INC LR15 {{ width // 8 * 16 }} ;;
    BLT.S LR8 LR15 full_group ;;
    {% endif %}
    {% if width % 8 %}
    {{ group(width % 8, 'tail') }}
    {% endif %}
    INC LR1 1 ; BLT.S LR1 {{ cr.limits }}.L channel ;;
    HALT ;;
