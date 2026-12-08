{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [1, 128 // in0_d2] | max %}
{# The low-weight multiply consumes the old R0 while loading the next channel. #}
{% macro channel(loop='', short=false, advance=false, step3=false) %}
{% if short %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop or advance %}; ADD LR12 LR12 {{ cr.channel_step }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 2 {% if loop or advance %}; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %} {% if loop %}; INC LR14 {{ 6 if step3 else 3 }} ; BLT.S LR14 LR15 {{ loop }}{% endif %} ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop or advance %}; ADD LR12 LR12 {{ cr.channel_step }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if loop or advance %}; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %} {% if loop %}; INC LR14 {{ 3 if step3 else 1 }} ; BLT.S LR14 {{ 'LR15' if step3 else cr.channel_counts ~ '.H' }} {{ loop }}{% endif %} ;;
{% endif %}
{% endmacro %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
    BLT.S LR11 CR0 skip_{{ tag }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ tag }} ;;
    SET LR12 CR0 ; SET LR10 LR11 ; SET LR13 LR8 ;;
{% if kh == 1 and kw == 1 and (in0_d3 - 1) // pack <= 32 %}
{% for j in range((in0_d3 - 1) // pack) %}
    BLT.S LR10 {{ cr.pack }} remainder_{{ tag }} ;;
    DEC LR10 {{ pack }} ; INC LR12 1 ;;
{% endfor %}
{% else %}
divide_{{ tag }}:
    BLT.S LR10 {{ cr.pack }} remainder_{{ tag }} ;;
    DEC LR10 {{ pack }} ; INC LR12 1 ; B divide_{{ tag }} ;;
{% endif %}
remainder_{{ tag }}:
    BEQ LR10 CR0 channels_{{ tag }} ;;
    INC LR13 {{ in0_d2 }} ; DEC LR10 1 ; B remainder_{{ tag }} ;;
channels_{{ tag }}:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR14 CR0 ;;
{% if kh == 1 and kw == 1 and in0_d1 >= 12 %}
channel_loop_{{ tag }}:
{% if in0_d1 == 128 %}
    {{ channel(short=true, advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(short=true, advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(advance=true) }}
    {{ channel('channel_loop_' ~ tag, short=true, step3=true) }}
    {{ channel(short=true, advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(short=true, advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(short=true, advance=(in0_d1 % 6 > 0)) }}
{% for i in range(in0_d1 % 6) %}
    {{ channel(advance=(i + 1 < in0_d1 % 6)) }}
{% endfor %}
{% else %}
    {{ channel(advance=true) }}
    {{ channel(advance=true) }}
    {{ channel('channel_loop_' ~ tag, short=true) }}
    {{ channel(advance=true) }}
    {{ channel(advance=true) }}
    {{ channel(short=true, advance=(in0_d1 % 3 > 0)) }}
{% for i in range(in0_d1 % 3) %}
    {{ channel(advance=(i + 1 < in0_d1 % 3)) }}
{% endfor %}
{% endif %}
{% else %}
{% if in0_d1 > 1 %}
channel_loop_{{ tag }}:
    {{ channel('channel_loop_' ~ tag) }}
{% endif %}
    {# Peel the final channel so the prefetch never crosses the input boundary. #}
    {{ channel() }}
{% endif %}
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
{% if kh == 1 and kw == 1 and in0_d1 >= 12 %}
    SET LR15 {{ cr.channel_counts }}.H ;;
    DEC LR15 {{ 13 + in0_d1 % 6 if in0_d1 == 128 else 4 + in0_d1 % 3 }} ;;
{% endif %}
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
