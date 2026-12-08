{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [1, 128 // in0_d2] | max %}
{# The low-weight multiply consumes the old R0 while loading the next channel. #}
{% macro channel(loop='') %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop %}; ADD LR12 LR12 {{ cr.channel_step }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if loop %}; LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR14 1 ; BLT.S LR14 {{ cr.channel_counts }}.H {{ loop }}{% endif %} ;;
{% endmacro %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
    BLT.S LR11 CR0 skip_{{ tag }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ tag }} ;;
    SET LR12 CR0 ; SET LR10 LR11 ; SET LR13 LR8 ;;
divide_{{ tag }}:
    BLT.S LR10 {{ cr.pack }} remainder_{{ tag }} ;;
    DEC LR10 {{ pack }} ; INC LR12 1 ; B divide_{{ tag }} ;;
remainder_{{ tag }}:
    BEQ LR10 CR0 channels_{{ tag }} ;;
    INC LR13 {{ in0_d2 }} ; DEC LR10 1 ; B remainder_{{ tag }} ;;
channels_{{ tag }}:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR14 CR0 ;;
{% if in0_d1 > 1 %}
channel_loop_{{ tag }}:
    {{ channel('channel_loop_' ~ tag) }}
{% endif %}
    {# Peel the final channel so the prefetch never crosses the input boundary. #}
    {{ channel() }}
    B end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.channel_counts }}.L ;;
    ADD LR5 LR5 {{ cr.channel_counts }}.L ;;
end_{{ tag }}:
{% if x + 1 < kw %}    INC LR11 1 ;;{% endif %}
{% endmacro %}
{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR11 LR2 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ;;
end_y_{{ y }}:
{% if y + 1 < kh %}    INC LR8 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
{% if padding %}    DEC LR1 {{ padding }} ;;{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for y in range(kh) %}{{ tap_row(y) }}{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    HALT ;;
