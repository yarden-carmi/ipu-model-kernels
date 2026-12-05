{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set width = in0_d3 %}
{% macro set_value(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for n in range(0, value, 255) %}    INC {{ reg }} {{ [255, value - n] | min }} ;;
{% endfor %}
{% endmacro %}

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

{% macro stage(mask) %}
    ACTIVATE.QUANTIZE identity {{ mask }} {{ qo }} {{ cr.staged }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.SUB ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ mask }} {{ qo }} {{ cr.staged }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
    BLT.S LR11 CR0 skip_{{ tag }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ tag }} ;;
    SET LR12 LR11 ; SET LR13 LR8 ; SET LR14 CR0 ;;
channels_{{ tag }}:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ; INC LR14 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; BLT.S LR14 {{ cr.in0_d1 }} channels_{{ tag }} ;;
    B end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
end_{{ tag }}:
{% if x + 1 < kw %}
    INC LR11 1 ;;
{% endif %}
{% endmacro %}

{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR11 LR2 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
{% for k in range(kw) %}    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
{% endfor %}
end_y_{{ y }}:
{% if y + 1 < kh %}
    INC LR8 1 ;;
    {{ advance('LR9', 'LR10', width, 'ky_' ~ y) }}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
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
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for y in range(kh) %}{{ tap_row(y) }}{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} full_store ;;
    {{ stage(cr.tail ~ '.L') }}
    B next_pixel ;;
full_store:
    {{ stage(ds) }}
    B block ;;
next_pixel:
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    {{ advance('LR6', 'LR7', width * stride, 'oy') }}
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    {{ set_value('LR0', 2 * out0_d3 * ((out0_d1 + 127) // 128)) }}
    {{ set_value('LR1', out0_d2) }}
    {{ set_value('LR2', 4) }}
    {{ set_value('LR13', 2 * out0_d3 * ((out0_d1 + 127) // 128)) }}
    {{ set_value('LR14', out0_d1) }}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
gather_channel:
    SET LR3 LR10 ; SET LR6 CR0 ;;
gather_group:
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR4 CR0 ;;
gather_x:
    SET LR12 LR3 ; SET LR5 CR0 ;;
gather_y:
    LD.MULT R0 LR12 {{ cr.staged }} ;;
    MULT.EE LR11 CR1 0 LR4 {{ ds }} {{ qo }} ; AGG.SUM.FIRST LR7 {{ cr.tail }}.H ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.staged }} ;;
    MULT.EE LR11 CR1 0 LR4 {{ ds }} {{ qo }} ; AGG.SUM LR7 {{ cr.tail }}.H ; DEC LR12 1 ; INC LR5 1 ;;
    INC LR7 1 ; ADD LR12 LR12 LR0 ;;
    BLT.S LR7 LR15 gather_no_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR7 CR0 ;;
gather_no_full:
    BLT.S LR5 LR1 gather_y ;;
    ADD LR3 LR3 {{ cr.blocks }} ; INC LR6 1 ;;
    ADD LR3 LR3 {{ cr.blocks }} ;;
    BLT.S LR6 LR2 gather_x ;;
{% if (out0_d2 * 4) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.gather_tail }}.L {{ qo }} {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
{% endif %}
    BLT.S LR3 LR13 gather_next_group ;;
    INC LR9 1 ; INC LR11 1 ;;
    BLT.S LR11 LR15 gather_same_block ;;
    SET LR11 CR0 ; INC LR10 2 ;;
gather_same_block:
    BLT.S LR9 LR14 gather_channel ;;
    HALT ;;
gather_next_group:
    SET LR6 CR0 ; B gather_group ;;
