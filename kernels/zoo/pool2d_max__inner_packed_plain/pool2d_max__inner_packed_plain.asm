{% set w = in0_d3 %}
{% set pack = 4 if w > 128 and w % 16 == 0 and in0_d2 % 4 == 0 else 1 %}
{% set tiles = (w + 127) // 128 %}
{% set group = (w * 4 + 127) // 128 if pack == 4 else 2 * tiles %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set slots = ['LR4', 'LR5', 'LR6', 'LR7'] %}
{% set indices = ['LR8', 'LR9', 'LR10', 'LR11'] %}
{% set loaded = {} %}
{% macro pool(y, tile) %}
    {% set taps = [] %}
    {% for dy in range(2) %}
        {% set start = (y + dy) * w + tile * 128 if pack == 4 else (dy * tiles + tile) * 128 %}
        {% set row = start // 128 %}
        {% set extra = (start + [128, w - tile * 128] | min - 1) // 128 %}
        {% for r in range(row, extra + 1) %}
            {% if loaded.get(r % 4) != r %}
    SET LR3 LR1 ;;
                {% if r %}INC LR3 {{ r }} ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} {{ slots[r % 4] }} ;;
                {% set _ = loaded.update({r % 4: r}) %}
            {% endif %}
        {% endfor %}
        {% for dx in range(2) %}
            {% set _ = taps.append((start + dx) % 512) %}
        {% endfor %}
    {% endfor %}
    {% for tap in taps %}
        {% if tap % 128 %}
    SET {{ indices[loop.index0] }} {{ slots[tap // 128] }} ;;
    INC {{ indices[loop.index0] }} {{ tap % 128 }} ;;
        {% endif %}
    {% endfor %}
    {% for tap in taps %}
    MULT.RC.VE {{ indices[loop.index0] if tap % 128 else slots[tap // 128] }} CR1 0 LR4 {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.window }} {{ 'LR4' if tile == 0 else 'LR12' }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR5 128 ; INC LR6 128 ; INC LR7 128 ;;
    INC LR6 128 ; INC LR7 128 ; SET LR12 CR1 ;;
    INC LR7 128 ; SET LR13 CR0 ;;
    INC LR13 2 ;;
group_loop:
{% for y in range(0, 4 if pack == 4 else 2, 2) %}
    {% for tile in range(tiles) %}
    {{ pool(y, tile) }}
    {% endfor %}
    LD.MULT R0 LR4 {{ cr.window }} ;;
    {% for tile in range(tiles) %}
    MULT.VE LR4 CR1 0 LR4 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR4' if tile == 0 else 'LR13' }}{% if not loop.last %} ; LD.MULT R0 LR12 {{ cr.window }}{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    INC LR1 {{ group }} ; BLT.S LR2 {{ cr.count }} group_loop ;;
    HALT ;;
