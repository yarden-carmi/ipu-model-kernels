{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro load_row() %}
    SET LR7 LR0 ;;
    {% for s in range((in0_d3 + 127) // 128) %}ADD LR7 LR7 LR5 ;;{% endfor %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% if in0_d3 > 128 %}INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ;;{% endif %}
{% endmacro %}

{# Clip edge taps before rendering. Interior iterations contain only
   tap words: address updates and the back edge share their slots. #}
{% macro columns(id, begin, count, taps, first) %}
    {% set base = begin - stride %}
    {% set unroll = count > 1 and count <= 32 %}
    SET LR4 CR0 {% if count > 1 and not unroll %}; SET LR3 CR0{% endif %} ;;
    {% if base or (count > 1 and not unroll) %}
        {% if base > 0 %}INC LR4 {{ base }}{% elif base < 0 %}DEC LR4 {{ -base }}{% endif %}{% if base and count > 1 and not unroll %} ; {% endif %}{% if count > 1 and not unroll %}DEC LR3 {{ count - 1 }}{% endif %} ;;
    {% endif %}
{{ id }}:
    {% for iteration in range(count if unroll else 1) %}
    {% for tap in range(taps) %}
    MULT.EE {{ 'LR4' if tap == 0 else 'LR6' }} CR1 0 LR8 {{ cr.one }}.L {{ q }} ; AGG.MAX{% if first and tap == 0 %}.FIRST{% endif %} LR14 {{ cr.one }}.L
    {% if tap == 0 %}; INC LR14 1 ; INC LR4 {{ stride }}{% endif %}
    {% if tap == 1 %}; ADD LR6 LR4 CR1{% elif tap > 1 %}; INC LR6 1{% endif %}
    {% if loop.last and count > 1 and not unroll %}; INC LR3 1 ; BLT.S LR3 CR0 {{ id }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro row(id, start, end, first, offset) %}
    {{ load_row() }}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    {% if offset %}INC LR14 {{ offset }} ;;{% endif %}
    {% set lo = [end, [start, (padding + stride - 1) // stride] | max] | min %}
    {% set hi = [lo, [end, (w + padding - k) // stride + 1] | min] | max %}
    {% for x in range(start, lo) %}
        {% set a = [0, x * stride - padding] | max %}
        {% set b = [w, x * stride - padding + k] | min %}
        {{ columns(id ~ '_left_' ~ x, a, 1, b - a, first) }}
    {% endfor %}
    {% if hi > lo %}{{ columns(id ~ '_body', lo * stride - padding, hi - lo, k, first) }}{% endif %}
    {% for x in range(hi, end) %}
        {% set a = [0, x * stride - padding] | max %}
        {% set b = [w, x * stride - padding + k] | min %}
        {{ columns(id ~ '_right_' ~ x, a, 1, b - a, first) }}
    {% endfor %}
{% endmacro %}

{% macro pixels(id, start, end, offset) %}
    SET LR5 LR2 ; ADD LR9 LR2 {{ cr.k }} ;;
    {% if padding %}
    BGE.S LR5 CR0 {{ id }}_first ;;
    SET LR5 CR0 ;;
{{ id }}_first:
    {% endif %}
    {{ row(id ~ '_first', start, end, true, offset) }}
{% for tap in range(k - 1) %}
    INC LR5 1 ;;
    BGE.S LR5 LR9 {{ id }}_done ;;
    BGE.S LR5 {{ cr.h }} {{ id }}_done ;;
    {{ row(id ~ '_more' ~ tap, start, end, false, offset) }}
{% endfor %}
{{ id }}_done:
{% endmacro %}

{% macro group(id, count) %}
{% for block in range((4 * out0_d3 + 127) // 128) %}
    {% for slot in range(count) %}
        {% set start = [0, block * 128 - slot * out0_d3] | max %}
        {% set end = [out0_d3, (block + 1) * 128 - slot * out0_d3] | min %}
        {% if end > start %}
            {% if slot %}INC LR2 {{ slot * stride }} ;;{% endif %}
            {{ pixels(id ~ '_b' ~ block ~ '_s' ~ slot, start, end, slot * out0_d3 + start - block * 128) }}
            {% if slot %}DEC LR2 {{ slot * stride }} ;;{% endif %}
        {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail if loop.last else cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% endmacro %}

    SET LR10 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
batch:
    SET LR0 LR10 ; SET LR13 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
{% if out0_d2 // 4 > 0 %}
output_y:
    {{ group('full', 4) }}
    INC LR2 {{ 4 * stride }} ;;
    BLT.S LR2 {{ cr.last_y }} output_y ;;
{% endif %}
{% if out0_d2 % 4 %}{{ group('last', out0_d2 % 4) }}{% endif %}
    ADD LR0 LR0 {{ cr.batch_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels }} channel ;;
    ADD LR10 LR10 {{ cr.input_plane }} ; INC LR15 1 ;;
    BLT.S LR15 LR11 batch ;;
    HALT ;;
