{# Each packed spatial pair shares a padded input group. #}
{% macro pixel(offset, tag) %}
{% for chunk in range((in0_d1 + 127) // 128) %}
{% set count = 128 if in0_d1 - chunk * 128 >= 128 else in0_d1 - chunk * 128 %}
{% set start = (offset + chunk * 128) % 128 %}
{% set first = (128 - start) if count > 128 - start else count %}
{% if start % 16 == 0 %}
    {# Aligned cyclic windows move a full output chunk at once. #}
    SET LR11 LR8 ; SET LR5 CR0 ;;
    INC LR11 {{ (offset + chunk * 128) // 128 }} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 {% if start %}; INC LR5 {{ start }}{% endif %} ;;
{% if first < count %}
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR7 ;;
{% endif %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% else %}
{% for part in range(2 if first < count else 1) %}
{% set n = first if part == 0 else count - first %}
{% set dst = 0 if part == 0 else first %}
{% set src = start if part == 0 else 0 %}
    SET LR11 LR8 ; SET LR5 CR0 ; SET LR2 CR0 ;;
    INC LR11 {{ (offset + chunk * 128) // 128 + part }} ; {% if src == 0 %}DEC LR5 1{% else %}INC LR5 {{ src - 1 }}{% endif %} ; {% if dst == 0 %}DEC LR2 1{% else %}INC LR2 {{ dst - 1 }}{% endif %} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    SET LR3 CR0 ;;
    {% if dst + n < 2 %}DEC LR3 {{ 2 - dst - n }}{% else %}INC LR3 {{ dst + n - 2 }}{% endif %} ;;
channel_{{ tag }}_{{ chunk }}_{{ part }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR5 1 {% if n > 1 %}; BLT.S LR2 LR3 channel_{{ tag }}_{{ chunk }}_{{ part }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    SET LR8 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
row:
{% if in0_d3 // 2 > 0 %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ in0_d3 // 2 - 1 }} ;;
group:
    {{ pixel(0, 'a') }}
    {{ pixel(in0_d1, 'b') }}
    ADD LR8 LR8 {{ cr.groupstride }} ; INC LR9 1 ; BLT.S LR9 LR10 group ;;
{% endif %}
{% if in0_d3 % 2 %}
    {{ pixel(0, 'c') }}
    ADD LR8 LR8 {{ cr.groupstride }} ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.groups }} row ;;
    HALT ;;
