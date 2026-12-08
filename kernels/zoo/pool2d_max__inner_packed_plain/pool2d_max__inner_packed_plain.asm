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

{% macro step(reg, delta) -%}
    {% if delta > 0 %}; INC LR{{ reg }} {{ delta }}{% elif delta < 0 %}; DEC LR{{ reg }} {{ -delta }}{% endif %}
{%- endmacro %}
{% macro stride(axis, col, row, off) -%}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.STRIDE {{ axis }} {{ col }} {{ row }} LR{{ 8 + off }}
{%- endmacro %}
{% macro quarter_join(src, dst, axis, col, row, count, label, limit) %}
    {% for p in range(4) %}
        {{ stride(axis, col, row, p) }} ; LD.MULT R0 LR7 {{ src }} ; INC LR7 1
        {% if loop.last %}; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR1 ; INC LR6 1 ; BLT.S LR6 {{ limit }} {{ label }}{% endif %} ;;
    {% endfor %}
    {% for p in range(4) %}
        {{ stride(axis, col, row, p) }} {% if p + 1 < count %}; LD.MULT R0 LR7 {{ src }} ; INC LR7 1{% endif %}
        {% if loop.last %}; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR1{% endif %} ;;
    {% endfor %}
{% endmacro %}
{# Radix passes split x by lane bits while concatenating consecutive y
   blocks: (y,x) = (1,128), (4,32), (16,8), (32,4), (64,2), (64,1). #}
{% macro quarters(stage, src, dst, groups, splits, rows) %}
    SET LR1 CR0 ;;
    DEC LR1 1 ;;
    {% for g in range(groups) %}
        {% for c in range(splits) %}
            {% set label = 'radix_' ~ stage ~ '_' ~ g ~ '_' ~ c %}
            SET LR7 CR0 ; SET LR6 CR0 ;;
            LD.MULT R0 LR7 {{ src }} {{ step(7, g * rows) }} ;;
{{ label }}:
            {{ quarter_join(src, dst, 64 if stage == 0 else 16,
                'on_inv' if c >= 2 else 'on', 'on_inv' if c % 2 else 'on',
                (rows - 1) % 4 + 1, label, cr.passes ~ ('.L' if stage == 0 else '.H')) }}
        {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro halves(stage, src, dst, groups, rows) %}
    {% set plan = namespace(ops=[], prev=0) %}
    {% for g in range(groups) %}
        {% for c in range(2) %}
            {% set x = (g // 16) * 32 + (g // 8) % 2 + (g // 4) % 2 * 16 + (g // 2) % 2 * 2 + g % 2 * 4 + c * 8 %}
            {% if stage != 4 or x < width %}
                {% for y in range(2 if stage == 2 else 1) %}
                    {% for p in range(1 if stage == 4 else 2) %}
                        {% set plan.ops = plan.ops + [(g * rows + y * 2 + p, c, p * 2, loop.last, x - plan.prev)] %}
                        {% if stage == 4 %}{% set plan.prev = x %}{% endif %}
                    {% endfor %}
                {% endfor %}
            {% endif %}
        {% endfor %}
    {% endfor %}
    SET LR7 CR0 {% if stage != 4 %}; SET LR1 CR0{% endif %} ;;
    LD.MULT R0 LR7 {{ src }} {% if stage != 4 %}; DEC LR1 1{% endif %} ;;
    {% for batch in plan.ops | batch(32) %}
        {% set base = loop.index0 * 32 %}
        {% for addr, c, off, store, delta in batch %}
            {% set i = base + loop.index0 %}
            {{ stride(64, 'on_inv' if c else 'on', 'off', off) }}
            {% if i + 1 < plan.ops | length %}; LD.MULT R0 LR7 {{ src }} {{ step(7, plan.ops[i + 1][0] - addr) }}{% endif %}
            {% if store %}
                {% if stage == 4 %}
                    {{ step(12, delta) }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ dst }} LR12
                {% else %}
                    ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR1
                {% endif %}
            {% endif %} ;;
        {% endfor %}
    {% endfor %}
    {% if stage == 4 %}INC LR12 {{ width - plan.prev }} ; INC LR13 1 ; BLT.S LR13 {{ cr.rows }}.L channel ;;{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; DEC LR0 1 ;;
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
    {{ horizontal('; SET LR10 CR1 ; SET LR11 CR1') }}
    INC LR10 1 ; INC LR11 2 ;;
    {{ quarters(0, cr.pooled, cr.tiles, 1, 2, height) }}
    {{ quarters(1, cr.tiles, cr.merge, 2, 4, (height + 3) // 4) }}
    {{ halves(2, cr.merge, cr.tiles, 8, 4) }}
    {{ halves(3, cr.tiles, cr.merge, 16, 2) }}
    {{ halves(4, cr.merge, cr.out0, 32, 1) }}
    HALT ;;
