{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ht = out0_d2 %}
{% set wt = out0_d3 %}
{% macro load(slot) -%}
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR{{ slot }} ; INC LR0 1
{%- endmacro %}
{% macro tap(slot, first, tail='', mask=8) %}
    MULT.RC.VE LR{{ slot }} CR1 0 LR{{ mask }} {{ full }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }} {{ tail }} ;;
{% endmacro %}
{% macro store_pooled(row) -%}
; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ q }} {{ cr.pooled }} LR{{ row }}
{%- endmacro %}
{% macro horizontal(tail='') %}
    {{ tap(15, true, '; SET LR4 LR14') }}
    {{ tap(6, false, mask=9) }}
    {{ tap(7, false, store_pooled(4) ~ ' ; INC LR14 1' ~ tail) }}
{% endmacro %}
{% macro window(previous, odd, tail='') %}
    {# Keep the overlapping odd input row and fetch the previous vertical
       result while committing the current one to a different scratch row. #}
    {% if previous is not none %}
    {{ tap(previous, true, '; ' ~ load(3)) }}
    {% endif %}
    {{ tap(3, previous is none, '; ' ~ load(odd) ~ (' ; INC LR2 1' if previous is not none else '')) }}
    {{ tap(odd, false, store_pooled(2) ~ (' ; LD.MULT.CYCLIC LR14 ' ~ cr.pooled ~ ' LR15' if previous is not none else '')) }}
    {% if previous is not none %}
    {{ horizontal(tail) }}
    {% endif %}
{% endmacro %}
{% macro put_tile(count, last_tile) %}
    {% for j in range(count) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
    {% if loop.first %}; SET LR4 {{ cr.dst_lo }} ; SET LR5 {{ cr.dst_hi }} {% else %}; ADDBI LRD4 {{ 2 if ht == 56 else 1 }} {% endif %}
    {% if loop.last %}; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds ~ '.H' if count < 16 else full }} {{ q }} {{ cr.tiles }} LR1 {% endif %}
    {% if loop.last and last_tile %}; SET LR7 CR1 {% endif %}
    {% if not (loop.last and last_tile) %}; LD.MULT R0 LR7 {{ cr.pooled }} ; INC LR7 1 {% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro gather_strided(columns, branch) %}
    {# Two interleaved columns per 32-lane sector. A cyclic window
       starting at lane 64 exposes the high sectors in the same order.
       Stride writes 16 useful lanes plus 16 lanes replaced by reshape. #}
    SET LR6 CR0 ; SET LR10 CR1 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.tiles }} LR8 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; INC LR15 64 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ; INC LR10 1 ;;
    {% for x in range(columns) %}
    {% set sector = x // 2 * 32 + x % 2 %}
    {% set offset = 0 if x == 0 else sector - ((x - 1) // 2 * 32 + (x - 1) % 2) %}
    {% set rc = 8 if x < 4 else 15 %}
    {% set xp = 'on_inv' if x % 2 else 'on' %}
    {% set yp = 'on_inv' if (x // 2) % 2 else 'on' %}
    MULT.RC.VE LR{{ rc }} CR1 0 LR8 {{ full }} {{ q }} ; ACC.STRIDE 32 {{ xp }} {{ yp }} LR8 ; LD.MULT.CYCLIC LR10 {{ cr.tiles }} LR8
      ; ADDBI LRD2 {{ offset }} ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;;
    MULT.RC.VE LR{{ rc }} CR1 0 LR8 {{ full }} {{ q }} ; ACC.STRIDE 32 {{ xp }} {{ yp }} LR9 ; LD.MULT.CYCLIC LR7 {{ cr.tiles }} LR8 ; ADDBI LRD4 16 {% if x + 1 == columns and branch %}; INC LR11 16 {% endif %};;
    {% for y in range(3) %}
    MULT.RC.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
      {% if y == 1 %}; ADDBI LRD2 16 {% endif %}
      {% if y == 2 %}; ADDBI LRD2 -16 {% endif %}
      {% if y > 0 %}; ADDBI LRD4 {{ 24 if y == 2 else 8 }} {% endif %}
      {% if y == 1 %}; LD.MULT.CYCLIC LR1 {{ cr.tiles }} LR8 {% endif %}
      {% if y == 2 %}; INC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12
          {% if x + 1 < columns %}; LD.MULT.CYCLIC LR8 {{ cr.tiles }} LR8 {% elif branch %}; BLT.S LR11 {{ cr.limits }}.H x_group {% endif %}
      {% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro transpose(columns, branch=false) %}
    {# Transpose eight decimated columns into 16-row tiles, then gather each column. #}
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR1 CR0 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ; SET LR7 CR0 ;;
    ADDB LRD2 LR11 ; DEC LR1 1 ; LD.MULT R0 LR7 {{ cr.pooled }} ;;
    {% for y in range((ht + 15) // 16) %}
    {{ put_tile([16, ht - y * 16] | min, loop.last) }}
    {% endfor %}

    {% if ht == 56 %}
    {{ gather_strided(columns, branch) }}
    {% else %}
    SET LR6 CR1 ; SET LR10 CR1 ; INC LR7 1 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; INC LR10 2 ; LD.MULT R0 LR8 {{ cr.tiles }} ;;
    {% set blocks = (ht + 7) // 8 %}
    {% for x in range(columns) %}
    {% set first_col, last_col = loop.first, loop.last %}
    {% for y in range(blocks) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
    {% if y == 0 %}
        ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }}
        {% if not first_col %}; ADDBI LRD2 {{ 8 if blocks % 2 == 0 else 16 }}{% endif %}
    {% else %}
        ; ADDBI LRD2 {{ 8 if y % 2 else -8 }} ; ADDBI LRD4 8
    {% endif %}
    {% if loop.last %}
        ; INC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12
        {% if not last_col %}; LD.MULT R0 LR8 {{ cr.tiles }}{% endif %}
    {% elif y % 2 %}
        ; LD.MULT R0 LR{{ [6, 7, 10][y // 2] }} {{ cr.tiles }}
    {% endif %}
    ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; DEC LR0 1 ;;
    DEC LR12 1 ;;
channel:
    {# Slot 128 holds each even row; slots 0 and 256 alternate odd rows. #}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR3 128 ;;
    ADD LR10 LR3 LR3 ;;
    ADD LR15 LR10 LR3 ;;
    SET LR6 LR15 ; SET LR7 LR15 ;;
    DEC LR6 1 ; INC LR7 1 ;;
    {{ load(3) }} ;;
    {{ window(none, 8) }}
    {% if ht >= 3 %}
pool_pair:
    {{ window(8, 10) }}
    {% set pair_limit = cr.limits ~ '.L' if ht % 2 else cr.rows ~ '.H' %}
    {{ window(10, 8, '; BLT.S LR2 ' ~ pair_limit ~ ' pool_pair' if ht >= 5 else '') }}
    {% endif %}
    {% if ht % 2 == 0 %}
    {{ window(8, 10) }}
    {% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.pooled }} LR15 ;;
    {{ horizontal(' ; SET LR11 CR0') }}

x_group:
    {{ transpose(8, ht == 56) }}
    {% if ht != 56 %}
    INC LR11 16 ;;
    BLT.S LR11 {{ cr.limits }}.H x_group ;;
    {% endif %}
    {% if wt % 8 %}
    {{ transpose(wt % 8) }}
    {% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.rows }}.L channel ;;
    HALT ;;
