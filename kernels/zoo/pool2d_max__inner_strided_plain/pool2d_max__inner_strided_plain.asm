{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set valid = cr.valid ~ '.L' %}
{% set act = act_out0 | default('identity') %}

{# Vertical pass: one physical segment per accumulator, one row loaded ahead. #}
{% macro vertical_row(label, taps, advance) %}
    SET LR3 CR0 ; SET LR4 LR0 ; SET LR5 LR0 ;;
{{ label }}_segment:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for j in range(taps) %}
    MULT.VE LR11 CR1 0 LR11 {{ valid }} {{ q }} ; ACC.MAX{% if j == 0 %}.FIRST{% endif %}
    {% if j + 1 < taps %}; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.segments }}
    {% else %}; INC LR1 1 ; INC LR3 1 ; INC LR5 1
    {% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ valid }} {{ q }} {{ cr.vertical }} LR1 ; SET LR4 LR5 ; BLT.S LR3 {{ cr.segments }} {{ label }}_segment ;;
    {% if advance %}ADD LR0 LR0 {{ cr.segments }} ;;{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; DEC LR1 1 ;;
channel:
    SET LR2 CR0 ;;
{% for y in range(padding) %}
{{ vertical_row('top' ~ y, k - padding + y, false) }}
{% endfor %}
{% if padding %}
    INC LR2 {{ padding }} ;;
{% endif %}
vertical_body:
{{ vertical_row('body', k, true) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.interior_end }} vertical_body ;;
{% for y in range(padding) %}
{{ vertical_row('bottom' ~ y, k - 1 - y, true) }}
{% endfor %}
{% for j in range(k - 1 - padding) %}
    ADD LR0 LR0 {{ cr.segments }} ;;
{% endfor %}
    INC LR15 1 ;;
    BLT.S LR15 LR13 channel ;;

{# Split a logical row at physical segment and output-store boundaries. #}
{% macro horizontal_piece(id, segment, lo, hi) %}
{% set base = segment * in0_d3 %}
{% set left = lo - padding - base %}
{% set last = hi - padding - base %}
{% set cross = last + k - 1 > in0_d3 and base + in0_d3 < w %}
    SET LR2 CR0 ; SET LR4 LR0 ; SET LR7 CR0 ;;
    INC LR7 {{ last }} {% if left < 0 %}; DEC LR2 {{ -left }}{% elif left %}; INC LR2 {{ left }}{% endif %} {% if segment %}; INC LR4 {{ segment }}{% endif %} ;;
    LD.MULT R0 LR4 {{ cr.vertical }} {% if cross %}; ADD LR8 LR4 CR1{% endif %} ;;
    {% if cross %}LD.MULT R1 LR8 {{ cr.vertical }} ;;{% endif %}
pixel_{{ id }}:
    SET LR5 LR2 ; SET LR6 LR2 ;;
    INC LR6 {{ k - 1 }} {% if left < 0 %}; BGE.S LR5 CR0 first_{{ id }}{% endif %} ;;
    {% if left < 0 %}SET LR5 CR0 ;;{% endif %}
first_{{ id }}:
    MULT.EE LR5 CR1 0 LR11 {{ valid }} {{ q }} ; AGG.MAX.FIRST LR3 {{ cr.one }}.L ; SET LR10 LR6 ; DEC LR6 1 ;;
    BLT.S LR10 {{ cr.in0_d3 }} bounded_{{ id }} ;;
    SET LR6 {{ cr.in0_d3 }} ;;
    DEC LR6 2 ;;
bounded_{{ id }}:
    BGE.S LR5 LR10 complete_{{ id }} ;;
    BGE.S LR5 {{ cr.segment_last }} {% if cross %}cross_{{ id }}{% else %}complete_{{ id }}{% endif %} ;;
next_{{ id }}:
    MULT.EE LR5 CR1 0 LR11 {{ valid }} {{ q }} ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR5 1 ; BLT.S LR5 LR6 next_{{ id }} ;;
{% if cross %}
    BLT.S LR10 {{ cr.in0_d3 }} complete_{{ id }} ;;
cross_{{ id }}:
    SET LR9 LR12 ; DEC LR10 1 ;;
spill_{{ id }}:
    MULT.EE LR9 CR1 0 LR11 {{ valid }} {{ q }} ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR10 spill_{{ id }} ;;
{% endif %}
complete_{{ id }}:
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR2 LR7 pixel_{{ id }} ;;
{% endmacro %}

{% macro horizontal_fast(id, segment, lo, hi) %}
    SET LR2 CR0 ; SET LR4 LR0 ; SET LR7 CR0 ;;
    INC LR2 {{ lo - padding - segment * in0_d3 }} ; INC LR7 {{ hi - 1 - padding - segment * in0_d3 }} {% if segment %}; INC LR4 {{ segment }}{% endif %} ;;
    LD.MULT R0 LR4 {{ cr.vertical }} ;;
fast_{{ id }}:
    SET LR5 LR2 ;;
{% for j in range(k) %}
    MULT.EE LR5 CR1 0 LR11 {{ valid }} {{ q }} ; AGG.MAX{% if j == 0 %}.FIRST{% endif %} LR3 {{ cr.one }}.L {% if j > 0 %}; INC LR5 1{% endif %} ;;
{% endfor %}
    INC LR2 1 ; INC LR3 1 ;;
    BGE.S LR7 LR2 fast_{{ id }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 127 ;;
horizontal_row:
{% for block in range((out0_d2 + 127) // 128) %}
    SET LR3 CR0 ;;
    {% for s in range(w // in0_d3) %}
        {% set lo = [0 if s == 0 else s * in0_d3 + padding, block * 128] | max %}
        {% set hi = [(s + 1) * in0_d3 + padding, (block + 1) * 128, out0_d2] | min %}
        {% set fastlo = [lo, s * in0_d3 + padding] | max %}
        {% set fasthi = [hi, (s + 1) * in0_d3 + padding - k + 1, w + padding - k + 1] | min %}
        {% if fastlo < fasthi %}
            {% if lo < fastlo %}{{ horizontal_piece(block ~ '_' ~ s ~ '_a', s, lo, fastlo) }}{% endif %}
            {{ horizontal_fast(block ~ '_' ~ s, s, fastlo, fasthi) }}
            {% if fasthi < hi %}{{ horizontal_piece(block ~ '_' ~ s ~ '_b', s, fasthi, hi) }}{% endif %}
        {% elif lo < hi %}{{ horizontal_piece(block ~ '_' ~ s, s, lo, hi) }}{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act }} {% if (block + 1) * 128 < out0_d2 %}{{ cr.full }}{% else %}{{ cr.tail }}{% endif %}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    ADD LR0 LR0 {{ cr.segments }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} horizontal_row ;;
    HALT ;;
