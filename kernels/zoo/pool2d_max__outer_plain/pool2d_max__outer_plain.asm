{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro pixels(id, start, end, slot, block) %}
{% if start < end %}
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    DEC LR14 {{ end - start }} ;;
    {% set ypos = start * stride - padding %}
    {% if ypos >= 0 %}INC LR3 {{ ypos }}{% else %}DEC LR3 {{ -ypos }}{% endif %} ; INC LR4 {{ slot * out0_d3 + start - block * 128 }} ;;
{{ id }}_y:
    SET LR5 LR3 ; SET LR9 CR0 ; SET LR8 CR0 ;;
{{ id }}_ky:
    BLT.S LR5 CR0 {{ id }}_next_y ;;
    BGE.S LR5 {{ cr.w }} {{ id }}_next_y ;;
    SET LR6 LR2 ;;
    {% if slot %}INC LR6 {{ stride }} ;;{% endif %}
    {% for tap in range(k) %}
    BLT.S LR6 CR0 {{ id }}_next_x_{{ tap }} ;;
    BGE.S LR6 {{ cr.h }} {{ id }}_next_x_{{ tap }} ;;
    SET LR7 LR0 ; SET LR12 LR6 ;;
    {% for s in range((in0_d2 + 127) // 128) %}ADD LR7 LR7 LR5 ;;{% endfor %}
    {% if in0_d2 > 128 %}
    BLT.S LR12 {{ cr.n128 }} {{ id }}_load_{{ tap }} ;;
    DEC LR12 128 ; INC LR7 1 ;;
    {% endif %}
{{ id }}_load_{{ tap }}:
    LD.MULT R0 LR7 {{ cr.in0 }} ; BGE.S LR8 CR1 {{ id }}_max_{{ tap }} ;;
    MULT.EE LR12 CR1 0 LR11 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; INC LR8 1 ;;
    BEQ CR0 CR0 {{ id }}_next_x_{{ tap }} ;;
{{ id }}_max_{{ tap }}:
    MULT.EE LR12 CR1 0 LR11 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
{{ id }}_next_x_{{ tap }}:
    INC LR6 1 ;;
    {% endfor %}
{{ id }}_next_y:
    INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.k }} {{ id }}_ky ;;
    INC LR3 {{ stride }} ; INC LR4 1 ; INC LR14 1 ;;
    BLT.S LR14 CR0 {{ id }}_y ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR11 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
x_pair:
{% for block in range((2 * out0_d3 + 127) // 128) %}
    {% for slot in range(2) %}
        {% set start = [0, block * 128 - slot * out0_d3] | max %}
        {% set end = [out0_d3, (block + 1) * 128 - slot * out0_d3] | min %}
        {% if slot and out0_d2 % 2 %}BGE.S LR15 {{ cr.last_x }} skip_{{ block }}_{{ slot }} ;;{% endif %}
        {{ pixels('p' ~ block ~ '_' ~ slot, start, end, slot, block) }}
        {% if slot and out0_d2 % 2 %}skip_{{ block }}_{{ slot }}:{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR2 {{ 2 * stride }} ; INC LR15 2 ;;
    BLT.S LR15 {{ cr.out0_d2 }} x_pair ;;
    {% for s in range((in0_d2 + 127) // 128) %}INC LR0 {{ in0_d3 }} ;;{% endfor %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.planes }} channel ;;
    HALT ;;
