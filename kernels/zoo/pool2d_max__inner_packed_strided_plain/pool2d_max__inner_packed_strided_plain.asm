{% set tiles = (w + 127) // 128 %}
{% macro mult(idx, cyclic=true) %}MULT.{{ 'RC.VE' if cyclic else 'VE' }} {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(base, ptr, ds=cr.full, qf=cr.qf_in0, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qf }}.L {{ base }} {{ ptr }}{% endmacro %}
{% macro index(reg, n) %}
    SET {{ reg }} CR0 ;;
{% if n %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ n | abs }} ;;
{% endif %}
{% endmacro %}
{% macro reduce_rows(t) %}
{% if t == 0 %}
    SET LR5 LR3 ; SET LR8 LR7 ; SET LR6 LR3 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% else %}
    SET LR9 CR1 ;;
    ADD LR5 LR3 LR9 ; ADD LR8 LR7 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR6 LR5 CR0 ;;
{% endif %}
    INC LR6 {{ tiles }} ;;
    BLT.S LR1 LR10 clipped_{{ t }} ;;
    BGE.S LR1 LR15 clipped_{{ t }} ;;
{# The two pointers alternate: advance the one not being loaded. #}
{% for tap in range(9) %}
    {{ mult('LR0', false) }} ; ACC.MAX{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; LD.MULT R0 {{ 'LR6' if tap % 2 == 0 else 'LR5' }} {{ cr.in0 }} ; INC {{ 'LR5' if tap % 2 == 0 else 'LR6' }} {{ 2 * tiles }}{% endif %} ;;
{% endfor %}
    BEQ LR0 LR0 reduced_{{ t }} ;;
clipped_{{ t }}:
    {{ mult('LR0', false) }} ; ACC.MAX.FIRST ;;
clipped_tap_{{ t }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ mult('LR0', false) }} ; ACC.MAX ; INC LR6 {{ tiles }} ; BLT.S LR6 LR8 clipped_tap_{{ t }} ;;
reduced_{{ t }}:
    {{ store(cr.horizontal, 'LR9') }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    {{ index('LR10', 4) }}
    SET LR15 {{ cr.h }} ;;
    DEC LR15 4 ;;
channel:
    SET LR1 CR0 ;;
column:
    SET LR3 LR1 ; SET LR4 LR1 ;;
    DEC LR3 4 ; INC LR4 5 ;;
    BGE.S LR3 CR0 left_ok ;;
    SET LR3 CR0 ;;
left_ok:
    BLT.S LR4 {{ cr.h }} right_ok ;;
    SET LR4 {{ cr.h }} ;;
right_ok:
{% if tiles == 2 %}
    ADD LR3 LR3 LR3 ; ADD LR4 LR4 LR4 ;;
{% endif %}
    ADD LR3 LR3 LR13 ; ADD LR4 LR4 LR13 ;;
    SET LR7 LR4 ;;
    DEC LR7 {{ tiles }} ; SET LR9 CR0 ;;
{% for t in range(tiles) %}
    {{ reduce_rows(t) }}
{% endfor %}

{# Adjacent chunks occupy adjacent cyclic slots, so shifts cross the seam. #}
{% macro load_pair(base) %}
    LD.MULT.CYCLIC LR0 {{ base }} LR0 ;;
{% if tiles == 2 %}
    LD.MULT.CYCLIC LR12 {{ base }} LR11 ;;
{% endif %}
{% endmacro %}
{% macro vertical(t, radius) %}
    {{ index('LR6', 128 * t - radius) }}
    {{ mult('LR6') }} ; ACC.MAX.FIRST ;;
    INC LR6 {{ radius }} ;;
    {{ mult('LR6') }} ; ACC.MAX ;;
    INC LR6 {{ radius }} ;;
    {{ mult('LR6') }} ; ACC.MAX ;;
{% endmacro %}
    {{ index('LR11', 128) }}
    SET LR12 CR1 ;;
{% if w == 224 %}
{# Packed storage supplies two 112-lane rows. Join them into 128+96. #}
    {{ load_pair(cr.horizontal) }}
    SET LR4 {{ cr.indices_low }} ; SET LR5 {{ cr.indices }} ;;
    SET LR6 LR4 ; SET LR7 LR5 ;;
    ADDBI LRD6 112 ;;
    {{ mult('LR0') }} ; ACC.MAX.FIRST ;;
    {{ mult('LR11') }} ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
    {{ mult('LR11') }} ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {{ store(cr.radius1, 'LR0') }} ; SET LR6 LR11 ;;
    INC LR6 16 ;;
    {{ mult('LR6') }} ; ACC.MAX.FIRST ;;
    {{ store(cr.radius1, 'LR12', cr.tail) }} ;;
{% endif %}
{% set joined = cr.radius1 if w == 224 else cr.horizontal %}
{% set reduced = cr.horizontal if w == 224 else cr.radius1 %}
    {{ load_pair(joined) }}
{% for t in range(tiles) %}
    {{ vertical(t, 1) }}
    {{ store(reduced, 'LR0' if t == 0 else 'LR12', cr.tail if loop.last else cr.full) }} ;;
{% endfor %}
    {{ load_pair(reduced) }}
    LD.MULT R0 LR0 {{ reduced }} ;;
{% if tiles == 2 %}
    LD.MULT R1 LR12 {{ reduced }} ;;
{% endif %}
{% for t in range(tiles) %}
    {{ vertical(t, 3) }}
{# Replace the clipped edge lanes using only radius-one windows strictly
   inside the image. These covers never consume cyclic wrap or tail padding. #}
{% for y in (range(4) | list) + (range(w - 4, w) | list) if y // 128 == t %}
    {% set a = [0, y - 4] | max %}
    {% set b = [w - 1, y + 4] | min %}
    {% set centers = [a + 1, b - 1] if b - a <= 5 else [a + 1, a + 4, b - 1] %}
    SET LR2 CR0 ; SET LR6 CR0 ;;
    {% if y % 128 or centers[0] %} {% if y % 128 %}INC LR2 {{ y % 128 }}{% endif %}{% if y % 128 and centers[0] %} ; {% endif %}{% if centers[0] %}INC LR6 {{ centers[0] }}{% endif %} ;; {% endif %}
{% for center in centers %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR2 {{ cr.one }}.L{% if not loop.first %} ; INC LR6 {{ center - centers[loop.index0 - 1] }}{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ store(cr.out0, 'LR14', cr.tail if loop.last else cr.full, cr.qf_out0, act_out0 | default('identity')) }} ;;
    INC LR14 1 ;;
{% endfor %}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.h }} column ;;
    ADD LR13 LR13 {{ cr.plane }} ;;
    BLT.S LR13 {{ cr.total }} channel ;;
    HALT ;;
