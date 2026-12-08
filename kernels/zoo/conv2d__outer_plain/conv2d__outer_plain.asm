{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set blocks = (in0_d1 + 127) // 128 %}
{% macro offset(r, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{# Load each tap's two weight digits once, then stream its valid pixels. #}
{% macro tap_row(x) %}
{% set dy = x - padding %}
{% set start = [0, (-dy + stride - 1) // stride] | max %}
{% set end = [out0_d2, (in0_d2 - dy + stride - 1) // stride] | min %}
{% if start > 0 %}    BLT.S LR5 CR1 skip_{{ x }} ;;{% endif %}
{% if end < out0_d2 %}
    SET LR14 CR0 ;;
    INC LR14 {{ [0, end] | max }} ;;
    BGE.S LR5 LR14 skip_{{ x }} ;;
{% endif %}
{% for y in range(kw) %}
{% set dx = y - padding %}
{% set first = [0, (-dx + stride - 1) // stride] | max %}
{% set last = [out0_d3, (in0_d3 - dx + stride - 1) // stride] | min %}
{% if last > first %}
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR8', (first * stride + dx) * blocks) }}
    {{ offset('LR9', first - 1) }}
    INC LR10 {{ last - 2 if last > 1 else 0 }} ; SET LR13 CR0 ;;
    SET LR11 LR8 ; SET LR12 LR9 ; INC LR13 {{ blocks }} ;;
block_{{ y }}_{{ x }}:
    LD.MULT R0 LR3 {{ cr.weights }} ; SET LR8 LR11 ; SET LR9 LR12 ;;
    INC LR3 1 ; LD.MULT R1 LR3 {{ cr.weights }} ;;
    INC LR3 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
{% if last - first > 1 %}
dot_{{ y }}_{{ x }}:
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 ; ADD LR8 LR8 {{ cr.pixel_step }} ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; BLT.S LR9 LR10 dot_{{ y }}_{{ x }} ;;
{% endif %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if blocks > 1 %}; INC LR11 1 ; DEC LR13 1{% endif %} ;;
{% if blocks > 1 %}    BNE LR13 CR0 block_{{ y }}_{{ x }} ;;{% endif %}
{% else %}
    INC LR3 {{ 2 * blocks }} ;;
{% endif %}
{% endfor %}
{% if start > 0 or end < out0_d2 %}
    B next_{{ x }} ;;
skip_{{ x }}:
    INC LR3 {{ 2 * kw * blocks }} ;;
next_{{ x }}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    SET LR3 LR2 ; SET LR7 LR6 ;;
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
{% for x in range(kh) %}
{% if x > 0 %}    ADD LR7 LR7 {{ cr.row_width }} ;;{% elif padding %}    SUB LR7 LR7 {{ cr.row_width }} ;;{% endif %}
    {{ tap_row(x) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR5 1 ; ADD LR6 LR6 {{ cr.row_step }} ;;
    BLT.S LR5 {{ cr.height }} row ;;
    INC LR1 1 ; SET LR2 LR3 ;;
    BLT.S LR1 {{ cr.channels }} channel ;;
    HALT ;;
