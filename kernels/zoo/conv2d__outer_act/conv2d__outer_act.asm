{% set chunks = (in0_d1 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set width = cr.width ~ '.L' %}
{% macro step(r, n) %}
{% for i in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro dot(y, x, k) %}
{% set tag = y ~ '_' ~ x ~ '_' ~ k %}
{% set dx = x - s0_padding %}
{% set start = 1 if dx < 0 else 0 %}
{% set end = out0_d3 - (1 if dx + (out0_d3 - 1) * s0_stride >= in0_d3 else 0) %}
    SET LR7 LR11 ; SET LR8 LR12 ; SET LR9 LR12 ;;
    {{ step('LR7', (start * s0_stride + dx) * chunks + k) }}
    {{ step('LR8', start - 1) }}
    {{ step('LR9', end - 2) }}
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.weights }} ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
pixels_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; INC LR8 1 ; AGG.SUM LR8 {{ full }} ; BGE.S LR8 LR9 last_{{ tag }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 {{ chunks * s0_stride }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; B pixels_{{ tag }} ;;
last_{{ tag }}:
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ;;
{% endmacro %}
{% macro tap_row(y) %}
{% set dy = y - s0_padding %}
    SET LR11 LR2 {% if dy %}; SET LR10 LR3{% endif %} ;;
{% if dy %}
    {{ step('LR10', dy) }}
    {% if dy < 0 %} BLT.S LR10 CR0 skip_{{ y }} ;; {% else %} BGE.S LR10 {{ cr.height }} skip_{{ y }} ;; {% endif %}
    {{ step('LR11', dy * in0_d3 * chunks) }}
{% endif %}
{% for x in range(s0_kw) %}
{% for k in range(chunks) %}{{ dot(y, x, k) }}{% endfor %}
{% endfor %}
{% if dy %}
    B next_{{ y }} ;;
skip_{{ y }}:
    INC LR6 {{ 2 * s0_kw * chunks }} ;;
next_{{ y }}:
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR14 CR0 ;;
    {{ step('LR14', 128 // out0_d3 - 1) }}
channel:
    SET LR2 CR0 ; SET LR3 CR0 ;;
packed_row:
    SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR6 LR4 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ width }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ width }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ width }} {{ qi }} ; ACC.ADD ;;
row:
    SET LR6 LR4 ;;
    INC LR6 2 ;;
{% for y in range(s0_kh) %}{{ tap_row(y) }}{% endfor %}
    {{ step('LR2', in0_d3 * chunks * s0_stride) }}
    INC LR3 {{ s0_stride }} ; BGE.S LR3 {{ cr.yend }} last_row ;;
    INC LR12 {{ out0_d3 }} ; INC LR13 1 ; BLT.S LR13 LR14 row ;;
    {{ store(width) }}
    INC LR1 1 ; B packed_row ;;
last_row:
    {{ store(cr.tail ~ '.L') }}
    INC LR1 1 ;;
    SET LR4 LR6 ; INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    HALT ;;
