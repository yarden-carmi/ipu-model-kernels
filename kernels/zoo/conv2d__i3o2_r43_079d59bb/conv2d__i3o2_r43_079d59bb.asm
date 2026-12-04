{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set width = in0_d3 %}

{# Keep packed coordinates as a row index and a lane remainder. #}
{% macro advance(row, lane, delta, tag) %}
{% if delta // 128 %}
    INC {{ row }} {{ delta // 128 }} ;;
{% endif %}
{% if delta % 128 %}
    INC {{ lane }} {{ delta % 128 }} ;;
    BLT.S {{ lane }} LR15 no_wrap_{{ tag }} ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ;;
no_wrap_{{ tag }}:
{% endif %}
{% endmacro %}

{% macro tap(y, x) %}
    SET LR12 LR9 {% if x %}; INC LR13 1 {% endif %};;
{% for c in range(cin) %}
{% if c == 0 %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if c + 1 < cin %}; LD.MULT R0 LR12 {{ cr.in0 }} {% endif %};;
{% endfor %}
{% endmacro %}

{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR13 LR10 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ;;
end_y_{{ y }}:
{% if y + 1 < kh %}
    INC LR8 1 ;;
    {{ advance('LR9', 'LR10', width, 'ky_' ~ y) }}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
{% for i in range((((cout + 127) // 128) * (1 + kh * kw * cin) + 127) // 128) %}
    INC LR5 {{ [128, ((cout + 127) // 128) * (1 + kh * kw * cin) - i * 128] | min }} ;;
{% endfor %}
{% for b in range((cout + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if b == (cout + 127) // 128 - 1 else cr.full }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if padding %}
    DEC LR1 {{ padding }} ; DEC LR6 {{ -((-padding * width) // 128) }} ;;
{% if (-padding * width) % 128 %}
    INC LR7 {{ (-padding * width) % 128 }} ;;
{% endif %}
{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; SET LR9 LR6 ; SET LR10 LR7 ;;
    SET LR8 CR0 ;;
    DEC LR8 {{ kh }} ;;
kernel_y:
    SET LR13 LR10 ;;
{% for x in range(kw) %}{{ tap(0, x) }}{% endfor %}
    INC LR8 1 ;;
    {{ advance('LR9', 'LR10', width, 'kernel_y') }}
    BLT.S LR8 CR0 kernel_y ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{ stride }} ;;
    {{ advance('LR6', 'LR7', stride, 'ox') }}
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    {{ advance('LR6', 'LR7', width * stride - ((in0_d3 - kw) // stride + 1) * stride, 'oy') }}
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    SET LR5 CR0 ; SET LR4 CR0 ;;
    DEC LR4 100 ;;
{% for i in range(((((cout + 127) // 128) * (1 + kh * kw * cin) + ((cout + 127) // 128)) + 127) // 128) %}
    INC LR5 {{ [128, ((cout + 127) // 128) * (1 + kh * kw * cin) + ((cout + 127) // 128) - i * 128] | min }} ;;
{% endfor %}
tokens:
{% for b in range((cout + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if b == (cout + 127) // 128 - 1 else cr.full }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 CR0 tokens ;;
    HALT ;;
