{% set pitch = (2 * in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}

{# LR0..2 track the first tap's y, packed row and phase. Each
   source channel stays in R0/R1 for all three horizontal taps. #}
{% macro next_y(tag, y, row, phase) %}
    INC {{ y }} 1 ; INC.MODP2 {{ phase }} CR1 1 ; BEQ {{ phase }} CR0 phase_{{ tag }} ;;
    INC {{ row }} {{ pitch }} ;;
phase_{{ tag }}:
{% endmacro %}

{% macro pixel(tag, left, right) %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; SET LR12 LR0 ; SET LR13 LR2 ; INC LR5 1 ;;
    SET LR14 LR1 ;;
ky_{{ tag }}:
    BLT.S LR12 CR0 skip_{{ tag }} ;;
    BGE.S LR12 {{ cr.height }} skip_{{ tag }} ;;
    SET LR9 LR3 ; SET LR6 LR14 ; SET LR7 {{ cr.channels }} ; BEQ LR13 CR0 xready_{{ tag }} ;;
    INC LR9 {{ in0_d3 }} ;;
xready_{{ tag }}:
    SET LR10 LR9 ; SET LR11 LR9 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    DEC LR10 1 ; INC LR11 1 ;;
ci_{{ tag }}:
    LD.MULT R0 LR6 {{ cr.in0 }} {% if pitch == 2 %}; ADD LR8 LR6 CR1{% endif %} ;;
    {% if pitch == 2 %}LD.MULT R1 LR8 {{ cr.in0 }} ;;{% endif %}
    {% for scalar in [ 'CR0' if left else 'LR10', 'LR9', 'CR0' if right else 'LR11' ] %}
    {% set last_tap = loop.last %}
    {% for digit in range(2) %}
    MULT.RC.VE LR15 {{ scalar }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 {% if last_tap and loop.last %}; ADD LR6 LR6 {{ cr.plane }} ; DEC LR7 1 ; BNE LR7 CR0 ci_{{ tag }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B advance_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.tap_rows }} ;;
advance_{{ tag }}:
    {{ next_y(tag, 'LR12', 'LR14', 'LR13') }}
    SET LR8 LR0 ;;
    INC LR8 3 ;;
    BLT.S LR12 LR8 ky_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}

    DEC LR0 1 ; DEC LR1 {{ pitch }} ; INC LR2 1 ;;
    DEC LR4 1 ;;
y_loop:
    SET LR3 CR0 ;;
    {{ pixel('left', true, in0_d3 == 1) }}
    {% if in0_d3 > 2 %}
x_loop:
    {{ pixel('middle', false, false) }}
    BLT.S LR3 {{ cr.last_x }} x_loop ;;
    {% endif %}
    {% if in0_d3 > 1 %}
    {{ pixel('right', false, true) }}
    {% endif %}
    {{ next_y('outer', 'LR0', 'LR1', 'LR2') }}
    BLT.S LR0 {{ cr.last_y }} y_loop ;;
    HALT ;;
