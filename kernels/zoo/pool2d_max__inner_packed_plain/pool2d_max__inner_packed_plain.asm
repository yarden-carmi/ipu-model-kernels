{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ht = out0_d2 %}
{% set wt = out0_d3 %}
{% macro load(slot) -%}
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR{{ slot }} ; INC LR0 1
{%- endmacro %}
{% macro taps(slot, first, center_tail='', left_tail='', right_tail='') %}
    {% set left, right = {3: (4, 5), 8: (6, 7), 10: (11, 14)}[slot] %}
    MULT.RC.VE LR{{ slot }} CR1 0 LR8 {{ full }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }} {{ center_tail }} ;;
    MULT.RC.VE LR{{ left }} CR1 0 LR9 {{ full }} {{ q }} ; ACC.MAX {{ left_tail }} ;;
    MULT.RC.VE LR{{ right }} CR1 0 LR8 {{ full }} {{ q }} ; ACC.MAX {{ right_tail }} ;;
{% endmacro %}
{% macro save() -%}
; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ q }} {{ cr.pooled }} LR2
{%- endmacro %}
{% macro window(previous, odd, tail='') %}
    {{ taps(previous, true, '; ' ~ load(3), '; ' ~ load(odd), '; INC LR2 1') }}
    {{ taps(3, false) }}
    {{ taps(odd, false, right_tail=save() ~ tail) }}
{% endmacro %}
{% macro put_tile(count, last_tile) %}
    {% for j in range(count) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0
    {% if loop.first %}; SET LR4 {{ cr.dst_lo }} ; SET LR5 {{ cr.dst_hi }} {% else %}; ADDBI LRD4 1 {% endif %}
    {% if loop.last %}; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds ~ '.H' if count < 16 else full }} {{ q }} {{ cr.tiles }} LR1 {% endif %}
    {% if not (loop.last and last_tile) %}; LD.MULT R0 LR7 {{ cr.pooled }} ; INC LR7 1 {% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro transpose(columns) %}
    {# Transpose eight decimated columns into 16-row tiles, then gather each column. #}
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR1 CR0 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ; SET LR7 CR0 ;;
    ADDB LRD2 LR11 ; DEC LR1 1 ; LD.MULT R0 LR7 {{ cr.pooled }} ;;
    {% for y in range((ht + 15) // 16) %}
    {{ put_tile([16, ht - y * 16] | min, loop.last) }}
    {% endfor %}

    SET LR6 CR1 ; SET LR7 CR1 ; SET LR10 CR1 ;;
    INC LR7 1 ; INC LR10 2 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; LD.MULT R0 LR8 {{ cr.tiles }} ;;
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
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; DEC LR0 1 ;;
    DEC LR12 1 ;;
channel:
    {# Slot 128 holds each even row; slots 0 and 256 alternate odd rows. #}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR3 128 ; INC LR4 127 ; INC LR5 129 ;;
    DEC LR6 1 ; INC LR7 1 ;;
    ADD LR10 LR3 LR3 ; ADD LR11 LR3 LR4 ; ADD LR14 LR3 LR5 ;;
    {{ load(3) }} ;;
    {{ taps(3, true, '; ' ~ load(8)) }}
    {# Slot 0 center is LR8; its adjacent indices are LR6 and LR7. #}
    {{ taps(8, false, right_tail=save()) }}
    {% if ht >= 3 %}
pool_pair:
    {{ window(8, 10) }}
    {% set pair_limit = cr.limits ~ '.L' if ht % 2 else cr.rows ~ '.H' %}
    {{ window(10, 8, '; BLT.S LR2 ' ~ pair_limit ~ ' pool_pair' if ht >= 5 else '') }}
    {% endif %}
    {% if ht % 2 == 0 %}
    {{ window(8, 10) }}
    {% endif %}

    SET LR11 CR0 ;;
x_group:
    {{ transpose(8) }}
    INC LR11 16 ;;
    BLT.S LR11 {{ cr.limits }}.H x_group ;;
    {% if wt % 8 %}
    {{ transpose(wt % 8) }}
    {% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.rows }}.L channel ;;
    HALT ;;
